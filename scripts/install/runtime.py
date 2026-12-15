#!/usr/bin/env python3
"""IVPS isolated Node.js/Go install and same-branch patch upgrade."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import urllib.parse
import urllib.request

REPO = "mohammadhejazirad/iran-vps-packages"
ROOT = Path("/opt/iran-vps/runtime")
NODE_SIGNERS = {
    "5BE8A3F6C8A5C01D106C0AD820B1A390B168D356",
    "DD792F5973C6DE52C432CBDAC77ABFA00DDBF2B7",
    "890C08DB8579162FEE0DF9DB8BEAB4DFCF555EF4",
    "C82FA3AE1CBEDC6BE46B9360C43CEC45C17AB93C",
    "108F52B48DB57BB0CC439B2997B01419BD92F80A",
    "655F3B5C1FB3FA8D1A0CA6BDE4A7D232B936D2FD",
    "A363A499291CBBC940DD62E41F10027AF002F8B0",
}
ALLOWED_HOSTS = {
    "github.com", "release-assets.githubusercontent.com",
    "objects.githubusercontent.com", "github-releases.githubusercontent.com"
}
MAX_BYTES = 155 * 1024 * 1024
MARKER = "# managed-by: iran-vps-packages runtime"


def fail(message):
    raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def request(url, token=None, limit=MAX_BYTES):
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or parsed.hostname not in ALLOWED_HOSTS | {"api.github.com"}:
        fail(f"Untrusted download host: {url}")
    class Redirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            p = urllib.parse.urlsplit(newurl)
            if p.scheme != "https" or p.hostname not in ALLOWED_HOSTS or p.username:
                fail("Untrusted GitHub Release redirect")
            if p.hostname != "api.github.com" and "Authorization" in req.headers:
                req.remove_header("Authorization")
            return super().redirect_request(req, fp, code, msg, headers, newurl)
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "ivps-runtime/1"}
    if token and parsed.hostname == "api.github.com":
        headers["Authorization"] = "Bearer " + token
    opener = urllib.request.build_opener(Redirect())
    with opener.open(urllib.request.Request(url, headers=headers), timeout=120) as r:
        content = r.read(limit + 1)
    if not content or len(content) > limit:
        fail("Missing or oversized GitHub Release asset")
    return content


def json_api(url):
    return json.loads(request(url, os.environ.get("GH_TOKEN"), 10 * 1024 * 1024))


def check_os():
    release = dict(line.split("=", 1) for line in Path("/etc/os-release").read_text().splitlines()
                   if "=" in line)
    if release.get("ID", "").strip('"') != "ubuntu" or release.get("VERSION_ID", "").strip('"') not in {"22.04", "24.04", "26.04"}:
        fail("Requires Ubuntu Server 22.04 / 24.04 / 26.04")
    if subprocess.check_output(["dpkg", "--print-architecture"], text=True).strip() != "amd64":
        fail("Runtime mirror currently supports amd64 only")


def branches(product):
    return ("22", "24", "26") if product == "nodejs" else ("1.26", "1.27")


def version_tuple(ver):
    if not re.fullmatch(r"[0-9]+(?:[.][0-9]+){1,2}", ver):
        fail("Unexpected version identifier")
    return tuple(int(part) for part in ver.split("."))


def version_for_channel(product, channel, value):
    version = version_tuple(value)
    if product == "nodejs":
        return version[0] == int(channel) and len(version) == 3
    return value.startswith(channel + ".") and len(version) == 3


def active_version(product, branch_root):
    exe = branch_root / "current/bin" / ("node" if product == "nodejs" else "go")
    if not exe.is_file():
        return None
    if product == "nodejs":
        output = subprocess.check_output([str(exe), "-v"], text=True, timeout=30).strip()
        match = re.fullmatch(r"v([0-9]+[.][0-9]+[.][0-9]+)", output)
    else:
        output = subprocess.check_output([str(exe), "version"], text=True, timeout=30).strip()
        match = re.search(r"\bgo([0-9]+[.][0-9]+[.][0-9]+)\b", output)
    if match is None:
        fail("Installed runtime binary reports an invalid version: " + output)
    return match.group(1)


def resolve_channel(product, channel, action):
    allowed = branches(product)
    if channel:
        if channel not in allowed:
            fail("Unsupported runtime channel: " + channel)
        return channel
    if action != "update":
        fail("Specify a branch, e.g. ivps install nodejs 26")
    existing = [major for major in allowed if (ROOT / product / major / "current").is_symlink()]
    if len(existing) != 1:
        fail("Update requires a branch because none or multiple versions are installed")
    return existing[0]


def check_release(product, channel, work):
    # Shared GitHub Releases contain PHP/PECL/database assets as well. Scan
    # paginated results so a maintained Node/Go branch never disappears.
    releases = []
    for page in range(1, 21):
        response = json_api(f"https://api.github.com/repos/{REPO}/releases?per_page=100&page={page}")
        if not isinstance(response, list):
            fail("Invalid GitHub release list")
        releases.extend(response)
        if len(response) < 100:
            break
    pattern = (rf"runtime-nodejs-{re.escape(channel)}-v[0-9]+[.][0-9]+[.][0-9]+-linux-amd64"
               if product == "nodejs" else
               rf"runtime-golang-{re.escape(channel)}-go[0-9]+[.][0-9]+[.][0-9]+-linux-amd64")
    choices = [r for r in releases if not r.get("draft") and not r.get("prerelease")
               and re.fullmatch(pattern, r.get("tag_name", ""))]
    if not choices:
        fail(f"No official, tested {product} {channel} Release published in IVPS repository")
    def record_version(record):
        return version_tuple(record["tag_name"].split("-")[3].lstrip("v").removeprefix("go"))
    release = max(choices, key=record_version)
    tag = release["tag_name"]
    assets = release.get("assets", [])
    names = {a["name"] for a in assets}
    meta_assets = {"manifest.json", "SHA256SUMS"}
    expected_name = (f"node-{release['tag_name'].split('-')[3]}-linux-x64.tar.xz"
                     if product == "nodejs" else
                     f"{release['tag_name'].split('-')[3]}.linux-amd64.tar.gz")
    needed = meta_assets | {expected_name}
    if product == "nodejs":
        needed |= {"SHASUMS256.txt.asc", "nodejs-pubring.kbx"}
    if names != needed or len(assets) != len(needed):
        fail("Runtime release missing mandatory or has unknown assets")
    for item in assets:
        name = item["name"]
        expected_url = f"https://github.com/{REPO}/releases/download/{tag}/{name}"
        if item.get("browser_download_url") != expected_url:
            fail("Unexpected release asset URL: " + name)
        (work / name).write_bytes(request(expected_url))
    return tag, expected_name, needed


def verify_bundle(product, channel, tag, archive, needed, work):
    lines = (work / "SHA256SUMS").read_text().splitlines()
    if len(lines) != len(needed - {"SHA256SUMS"}):
        fail("Unrecognized runtime checksum list length")
    seen = set()
    for line in lines:
        match = re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_.-]+)", line)
        if not match:
            fail("Unsafe SHA256SUMS entry")
        digest, name = match.groups()
        if name not in needed or name == "SHA256SUMS" or name in seen:
            fail("Missing, repeated or unknown SHA256SUMS entry")
        seen.add(name)
        if sha((work / name).read_bytes()) != digest:
            fail("Runtime download checksum mismatch: " + name)
    if seen != needed - {"SHA256SUMS"}:
        fail("Incomplete checksum list")
    m = json.loads((work / "manifest.json").read_text())
    if (m.get("schema") != 1 or m.get("family") != "runtime"
        or m.get("product") != product or m.get("channel") != channel
        or m.get("release_tag") != tag or m.get("filename") != archive
        or not version_for_channel(product, channel, m.get("version", ""))):
        fail("Invalid or mismatched runtime manifest")
    if m.get("archive_sha256") != sha((work / archive).read_bytes()):
        fail("Archive digest does not match manifest")
    if product == "nodejs":
        if m.get("node_keys_commit") != "55afc97b126f104b8d265b4501f0b945230a33f0":
            fail("Unexpected nodejs/release-keys trust revision")
        if m.get("node_keyring_sha256") != sha((work / "nodejs-pubring.kbx").read_bytes()):
            fail("Node.js keyring digest mismatch")
        if m.get("node_release_signer") not in NODE_SIGNERS:
            fail("Unrecognized Node.js release manager signer")
        result = subprocess.run(
            ["gpgv", "--status-fd", "1", "--keyring", str(work / "nodejs-pubring.kbx"),
             "--output", str(work / "SHASUMS256.txt"), str(work / "SHASUMS256.txt.asc")],
            capture_output=True, text=True, timeout=30)
        if result.returncode:
            fail("Upstream Node.js signature verification failed")
        if not any(row.startswith("[GNUPG:] VALIDSIG ") and
                   row.split()[-1].upper() == m["node_release_signer"]
                   for row in result.stdout.splitlines()):
            fail("Node.js signature is not from approved release key")
        expected = f"{m['archive_sha256']}  {archive}"
        if expected not in (work / "SHASUMS256.txt").read_text().splitlines():
            fail("Signed Node.js SHASUMS does not match downloaded archive")
    else:
        if m.get("signature") != "go-dev-https-metadata-sha256-no-independent-gpg":
            fail("Unexpected Go provenance")
    return m["version"]


def verify_members(path, root_name):
    with tarfile.open(path, "r:*") as archive:
        members = archive.getmembers()
        if len(members) > 40000:
            fail("Runtime archive has too many members")
        for obj in members:
            parts = PurePosixPath(obj.name).parts
            if (not parts or parts[0] != root_name or ".." in parts or
                PurePosixPath(obj.name).is_absolute() or
                not (obj.isdir() or obj.isfile() or obj.issym() or obj.islnk())):
                fail("Unsafe tar member or path: " + obj.name)
            if obj.issym() or obj.islnk():
                # Resolve symlinks relative to their directory; ensure
                # all link targets stay inside the extracted runtime root.
                import posixpath
                target = (posixpath.normpath(posixpath.join(posixpath.dirname(obj.name), obj.linkname))
                          if obj.issym() else posixpath.normpath(obj.linkname))
                if not (target == root_name or target.startswith(root_name + "/")):
                    fail("Runtime archive link escapes the extraction root")
        return members


def ensure_runtime_libs(product):
    if product != "nodejs":
        return
    import ctypes.util
    if ctypes.util.find_library("atomic"):
        return
    # Node.js 26+ official Linux binaries may link libatomic.so.1.
    # This package is signed by the configured Ubuntu APT repository.
    print("Installing missing Node.js runtime library: libatomic1")
    env = dict(os.environ, DEBIAN_FRONTEND="noninteractive")
    subprocess.run(["apt-get", "-o", "Acquire::Retries=3", "update"],
                   check=True, timeout=600, env=env)
    plan = subprocess.check_output(
        ["apt-get", "-s", "install", "-y", "--no-install-recommends", "libatomic1"],
        text=True, timeout=120, env=env)
    if re.search(r"^Remv ", plan, re.M):
        fail("Installing libatomic1 would remove packages")
    subprocess.run(["apt-get", "install", "-y", "--no-install-recommends", "--no-remove", "libatomic1"],
                   check=True, timeout=600, env=env)


def activate(product, channel, version, archive, work, global_mode):
    branch_root = ROOT / product / channel
    release_root = branch_root / "releases"
    release_root.mkdir(parents=True, exist_ok=True)
    if branch_root.is_symlink() or release_root.is_symlink():
        fail("Untrusted symlink in runtime installation path")
    active = active_version(product, branch_root)
    if active and version_tuple(active) > version_tuple(version):
        fail("Downgrade forbidden: installed %s, mirrored %s" % (active, version))
    if active == version:
        print(f"{product} {version} already installed; no patch change")
        if global_mode:
            set_global(product, channel)
        return
    target = release_root / version
    if target.exists() or target.is_symlink():
        fail("Target runtime patch release already exists; refusing overwrite: " + str(target))
    stage = Path(tempfile.mkdtemp(prefix=".ivps-stage-", dir=release_root))
    root_name = (f"node-v{version}-linux-x64" if product == "nodejs" else "go")
    try:
        verify_members(work / archive, root_name)
        subprocess.run(["tar", "-xf", str(work / archive), "--no-same-owner",
                        "-C", str(stage)], check=True, timeout=180)
        installed = stage / root_name
        if not installed.is_dir():
            fail("Missing expected root in runtime release")
        # No moved release directory may remain mode 0700 from mkdtemp.
        installed.chmod(0o755)
        stage.chmod(0o755)
        binary = installed / "bin" / ("node" if product == "nodejs" else "go")
        if not binary.is_file():
            fail("Official runtime binary missing")
        output = subprocess.check_output([str(binary), "-v"] if product == "nodejs"
                                         else [str(binary), "version"], text=True, timeout=30)
        if version not in output:
            fail("Runtime smoke failed: " + output)
        if product == "nodejs":
            npm = installed / "bin/npm"
            node_env = dict(os.environ)
            node_env["PATH"] = str(installed / "bin") + ":" + node_env.get("PATH", "")
            subprocess.run([str(npm), "--version"], check=True, timeout=30,
                           stdout=subprocess.DEVNULL, env=node_env)
        else:
            subprocess.run([str(binary), "env", "GOVERSION"], check=True, timeout=30,
                           stdout=subprocess.DEVNULL)
        os.replace(installed, target)
        current = branch_root / "current"
        if current.exists() and not current.is_symlink():
            fail("Refusing to overwrite an unmanaged current directory")
        temp_link = branch_root / (".current-" + str(os.getpid()))
        temp_link.symlink_to(target)
        os.replace(temp_link, current)
        print(f"Installed/updated {product} {channel} to patch {version}. Previous releases retained.")
        if global_mode:
            set_global(product, channel)
    finally:
        shutil.rmtree(stage, ignore_errors=True)


def set_global(product, channel):
    names = ("node", "npm", "npx", "corepack") if product == "nodejs" else ("go", "gofmt")
    directory = Path("/usr/local/bin")
    directory.mkdir(mode=0o755, parents=True, exist_ok=True)
    for name in names:
        source = ROOT / product / channel / "current/bin" / name
        if not source.exists():
            if name == "corepack":
                continue
            fail("Expected runtime executable missing: " + str(source))
        path = directory / name
        if path.exists() or path.is_symlink():
            if path.is_symlink() or not path.is_file():
                fail(f"Unmanaged global executable {path}; won't overwrite")
            with path.open("rb") as stream:
                beginning = stream.read(200)
            if MARKER.encode() not in beginning:
                fail(f"Unmanaged global executable {path}; won't overwrite")
    for name in names:
        source = ROOT / product / channel / "current/bin" / name
        if not source.exists():
            continue
        path = directory / name
        fd, scratch = tempfile.mkstemp(prefix=".ivps-global-", dir=directory)
        try:
            with os.fdopen(fd, "w") as stream:
                stream.write(f'#!/usr/bin/env bash\n{MARKER}\nexec "{source}" "$@"\n')
            os.chmod(scratch, 0o755)
            os.replace(scratch, path)
        finally:
            if os.path.exists(scratch):
                os.unlink(scratch)
    print(f"Global CLI points to {product} {channel}. No /usr/bin files changed.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("install", "update", "status"))
    parser.add_argument("product", choices=("nodejs", "golang"))
    parser.add_argument("channel", nargs="?")
    parser.add_argument("--global", dest="global_mode", action="store_true")
    args = parser.parse_args()
    if args.action != "status" and os.geteuid():
        fail("Run installation with sudo/root")
    if args.action != "status":
        check_os()
    channel = resolve_channel(args.product, args.channel, args.action)
    branch_root = ROOT / args.product / channel
    if args.action == "status":
        print(active_version(args.product, branch_root) or "not installed")
        return
    if args.action == "update" and not active_version(args.product, branch_root):
        fail("Cannot update an uninstalled branch. Use install first.")
    lock_path = Path("/var/lock/ivps-runtime.lock")
    with lock_path.open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        work = Path(tempfile.mkdtemp(prefix="ivps-runtime-"))
        try:
            tag, archive, needed = check_release(args.product, channel, work)
            version = verify_bundle(args.product, channel, tag, archive, needed, work)
            ensure_runtime_libs(args.product)
            activate(args.product, channel, version, archive, work, args.global_mode)
        finally:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError,
            urllib.error.URLError, json.JSONDecodeError, tarfile.TarError) as error:
        print("IVPS runtime install refused: " + str(error), file=sys.stderr)
        raise SystemExit(1)
