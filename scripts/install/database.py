#!/usr/bin/env python3
"""Build and consume codename-specific database bundles with vendor APT evidence."""
import argparse
import bz2
from dataclasses import dataclass
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
import functools
import gzip
import hashlib
import json
import lzma
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

REPO = "mohammadhejazirad/iran-vps-packages"
DISTROS = {"jammy": "22.04", "noble": "24.04", "resolute": "26.04"}
SUPPORTED = {
    "postgresql": ("14", "16", "18", "19"),
    "mariadb": ("11.8", "12.3"),
    "mysql": ("8.4", "9.7"),
    "redis": ("8.2", "8.10", "8.12"),
    "mongodb": ("8.0", "9.0"),
}
PUBLIC_ENABLED = frozenset({"postgresql", "mariadb"})
HOSTS = {
    "apt.postgresql.org", "www.postgresql.org", "deb.mariadb.org",
    "mariadb.org", "supplychain.mariadb.com", "mirror.mariadb.org", "dlm.mariadb.com",
    "mariadb.mirrors.ovh.net", "downloads.mariadb.com",
    "repo.mysql.com", "packages.redis.io", "repo.mongodb.org", "pgp.mongodb.com",
    "api.github.com", "github.com", "objects.githubusercontent.com",
    "release-assets.githubusercontent.com", "github-releases.githubusercontent.com",
}
MAX_META = 128 * 1024**2
MAX_ASSET = 1900 * 1024**2
TOKEN = re.compile(r"[A-Za-z0-9._+-]+", re.ASCII)
HASH = re.compile(r"[0-9a-f]{64}", re.ASCII)


@dataclass(frozen=True)
class Profile:
    family: str
    major: str
    codename: str
    base: str
    suite: str
    component: str
    key: str
    pin: str
    packages: tuple
    same_major: tuple
    sources: bool

    @property
    def prefix(self):
        return f"db-{self.family}-{self.major}-{self.codename}-amd64-"


def profile(family, major, codename):
    if codename not in DISTROS or major not in SUPPORTED.get(family, ()):
        raise ValueError(f"Unknown matrix entry: {family} {major} {codename}")
    if family == "mongodb" and (major, codename) == ("8.0", "resolute"):
        raise ValueError("MongoDB 8.0 has no upstream server DEB for Ubuntu 26.04; use 9.0")
    if family == "redis" and ((major == "8.2" and codename == "resolute") or
                              (major == "8.10" and codename != "resolute")):
        raise ValueError("Redis alternate branch is 8.2 for Ubuntu 22.04/24.04, and 8.10 for Ubuntu 26.04")
    prefix = (family, major, codename)
    if family == "postgresql":
        engine = (f"postgresql-{major}", f"postgresql-client-{major}")
        return Profile(*prefix, "https://apt.postgresql.org/pub/repos/apt", f"{codename}-pgdg", "main",
                       "https://www.postgresql.org/media/keys/ACCC4CF8.asc",
                       "B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8",
                       (*engine, "postgresql-common", "postgresql-client-common", "libpq5"), engine, True)
    if family == "mariadb":
        engine = ("mariadb-server", "mariadb-server-core", "mariadb-client", "mariadb-client-core",
                  "mariadb-common", "libmariadb3", "mariadb-backup")
        return Profile(*prefix, f"https://dlm.mariadb.com/repo/mariadb-server/{major}/repo/ubuntu", codename, "main",
                       "https://supplychain.mariadb.com/mariadb-keyring-2019.gpg",
                       "177F4010FE56CA3336300305F1656F24C74CD1D8", engine, engine, True)
    if family == "mysql":
        engine = ("mysql-server", "mysql-client", "mysql-common", "mysql-community-server",
                  "mysql-community-server-core", "mysql-community-client",
                  "mysql-community-client-core", "mysql-community-client-plugins")
        return Profile(*prefix, "https://repo.mysql.com/apt/ubuntu", codename, f"mysql-{major}-lts",
                       "https://repo.mysql.com/RPM-GPG-KEY-mysql-2025",
                       "BCA43417C3B485DD128EC6D4B7B3B788A8D3785C", engine, engine, True)
    if family == "redis":
        engine = ("redis", "redis-server", "redis-tools")
        return Profile(*prefix, "https://packages.redis.io/deb", codename, "main",
                       "https://packages.redis.io/gpg",
                       "54318FA4052D1E61A6B6F7BB5F4349D6BF53AA0C", engine, engine, False)
    return Profile(*prefix, "https://repo.mongodb.org/apt/ubuntu", f"{codename}/mongodb-org/{major}", "multiverse",
                   "https://pgp.mongodb.com/server-8.0.asc" if major == "8.0" else "https://pgp.mongodb.com/server-9.asc",
                   "4B0752C1BCA238C0B4EE14DC41DE058A4E7DCA05" if major == "8.0"
                   else "B3B42B6C39E5CDDEC0A27E3CF366D55B602E502D",
                   ("mongodb-org-server", "mongodb-mongosh", "mongodb-database-tools"),
                   ("mongodb-org-server",), False)


def run(*cmd, capture=False, **kwargs):
    env = {**os.environ, "LC_ALL": "C", "DEBIAN_FRONTEND": "noninteractive"}
    return subprocess.run(cmd, check=True, text=True, env=env, capture_output=capture, **kwargs)


def download(url, dest, cap=MAX_META, expected=None):
    """Bound writes and verify hashes prior to consuming vendor input."""
    if urllib.parse.urlsplit(url).scheme != "https" or urllib.parse.urlsplit(url).hostname not in HOSTS:
        raise ValueError(f"Untrusted origin: {url}")

    class HTTPS(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            split = urllib.parse.urlsplit(newurl)
            if split.scheme != "https" or split.username or not (
                split.hostname in HOSTS or (
                    urllib.parse.urlsplit(url).hostname in {"dlm.mariadb.com", "deb.mariadb.org"}
                    and split.hostname == "storage.googleapis.com"
                )
        ):
                raise ValueError(f"Unexpected download redirect to {split.hostname}")
            return super().redirect_request(req, fp, code, msg, headers, newurl)

    opener = urllib.request.build_opener(HTTPS())
    req = urllib.request.Request(url, headers={"User-Agent": "iran-vps-packages/database"})
    got = hashlib.sha256()
    size = 0
    with opener.open(req, timeout=60) as response, dest.open("wb") as stream:
        while chunk := response.read(1024 * 1024):
            size += len(chunk)
            if size > cap:
                raise ValueError(f"Download exceeded the size limit: {dest.name}")
            got.update(chunk)
            stream.write(chunk)
    if not size or (expected is not None and (got.hexdigest(), size) != expected):
        raise ValueError(f"Hash or length mismatch: {dest.name}")


def signed_release(p, directory):
    key = directory / "upstream-key"
    signed = directory / "InRelease"
    with tempfile.TemporaryDirectory() as h:
        base = ("gpg", "--homedir", h, "--no-default-keyring", "--batch", "--no-auto-key-retrieve")
        keyring = Path(h) / "vendor.gpg"
        if key.read_bytes().startswith(b"-----BEGIN"):
            run(*base, "--dearmor", "--output", str(keyring), str(key), capture=True)
        else:
            shutil.copyfile(key, keyring)
        result = run(*base, "--keyring", str(keyring), "--status-fd", "2",
                     "--decrypt", str(signed), capture=True)
    records = [line.split() for line in result.stderr.splitlines() if line.startswith("[GNUPG:] VALIDSIG ")]
    if not records or any(r[-1] != p.pin for r in records):
        raise ValueError("Unapproved vendor signing key")
    release = next(paragraphs(result.stdout))
    if p.suite not in {release.get("Codename"), release.get("Suite")}:
        raise ValueError(f"Vendor-signed release is not for suite {p.suite}")
    if "Valid-Until" in release:
        valid = parsedate_to_datetime(release["Valid-Until"])
        if datetime.now(timezone.utc) >= valid:
            raise ValueError("Vendor-signed APT metadata expired")
    hashes = {}
    for line in release["SHA256"].splitlines():
        if line.strip():
            digest, length, path = line.split()
            if not HASH.fullmatch(digest) or path in hashes:
                raise ValueError("Malformed vendor SHA256 section")
            hashes[path] = (digest, int(length))
    return hashes


def paragraphs(text):
    item = {}
    last = None
    for line in text.splitlines() + [""]:
        if not line:
            if item:
                yield item
                item = {}
                last = None
        elif line.startswith((" ", "\t")) and last:
            item[last] += "\n" + line[1:]
        else:
            key, sep, value = line.partition(":")
            if not sep or key in item:
                raise ValueError("Invalid APT control record")
            last = key
            item[key] = value.lstrip()


def index_path(hashes, prefix):
    for suffix in (".xz", ".gz", ".bz2", ""):
        path = prefix + suffix
        if path in hashes:
            return path
    raise ValueError(f"No signed upstream index for {prefix}")


def index_rows(file, index, expect):
    if digest_file(file) != expect:
        raise ValueError(f"Unverified index: {index}")
    readers = {".xz": lzma.open, ".gz": gzip.open, ".bz2": bz2.open}
    with readers.get(Path(index).suffix, open)(file, "rt", encoding="utf-8", errors="replace") as stream:
        content = stream.read(MAX_META + 1)
    if len(content) > MAX_META:
        raise ValueError("Uncompressed index exceeds safety limit")
    return paragraphs(content)


def digest_file(path):
    if not path.is_file() or path.is_symlink():
        raise ValueError(f"Local asset must be a regular file: {path.name}")
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest(), path.stat().st_size


@functools.lru_cache(maxsize=4096)
def newer(a, b):
    return subprocess.run(["dpkg", "--compare-versions", a, "gt", b], check=False).returncode == 0


def select_packages(p, rows):
    choices = {name: {} for name in p.packages}
    for r in rows:
        name, version = r.get("Package"), r.get("Version")
        if name not in choices or not version or r.get("Architecture") not in {"amd64", "all"}:
            continue
        if name in p.same_major and not re.match(re.escape(p.major) + r"[.]", version.split(":", 1)[-1]):
            continue
        if version in choices[name] and choices[name][version] != r:
            raise ValueError(f"Ambiguous {name} {version} in signed index")
        choices[name][version] = r
    missing = [name for name, candidates in choices.items() if not candidates]
    if missing:
        raise ValueError(f"No compatible package candidates in the signed index: {', '.join(missing)}")
    shared = set.intersection(*(set(choices[name]) for name in p.same_major))
    if not shared:
        raise ValueError("No matching complete engine version from official signed index")
    def latest(versions):
        return functools.reduce(lambda a, b: b if newer(b, a) else a, sorted(versions))
    engine = latest(shared)
    return [choices[name][engine if name in p.same_major else latest(choices[name])] for name in p.packages]


def safe_path(path):
    parts = Path(path).parts
    if urllib.parse.urlsplit(path).scheme or not parts or ".." in parts or not all(re.fullmatch(r"[A-Za-z0-9._+:~-]+", part) for part in parts):
        raise ValueError("Unsafe path in signed APT index")
    return urllib.parse.quote(path, safe="/._+-:~")


def package_asset(record):
    name = record["Package"]
    version = re.sub(r"[^A-Za-z0-9.-]", "-", record["Version"])
    file = f"{name}_{version}_{record['Architecture']}.deb"
    if not TOKEN.fullmatch(file):
        raise ValueError("Unsafe package filename")
    return file


def expected_deb(row):
    return row["SHA256"], int(row["Size"])


def verify_deb(file, row):
    expect = expected_deb(row)
    if digest_file(file) != expect:
        raise ValueError(f"Vendor digest or size mismatch: {file.name}")
    actual = [run("dpkg-deb", "-f", str(file), key, capture=True).stdout.strip()
              for key in ("Package", "Version", "Architecture")]
    if actual != [row["Package"], row["Version"], row["Architecture"]]:
        raise ValueError(f"DEB identity mismatch: {file.name}")


def source_matches(rows, packages):
    wanted = set()
    for r in packages:
        source = r.get("Source", r["Package"])
        match = re.fullmatch(r"([a-z0-9.+-]+)(?: \(([^ ()]+)\))?", source)
        if not match:
            raise ValueError("Unexpected upstream Source field")
        wanted.add((match[1], match[2] or r["Version"]))
    matches = {(r.get("Package"), r.get("Version")): r for r in rows}
    return [matches[source] for source in sorted(wanted)]


def source_assets(row):
    result = []
    for line in row["Checksums-Sha256"].splitlines():
        if not line.strip():
            continue
        digest, length, file = line.split()
        if not HASH.fullmatch(digest) or not re.fullmatch(r"[A-Za-z0-9._+~-]+", file):
            raise ValueError("Invalid source asset in signed index")
        # GitHub rewrites reserved characters; prefix with a stable full digest.
        published = digest + "-" + re.sub(r"[^A-Za-z0-9._-]", "-", file)
        result.append((f"{row['Directory']}/{file}", published, (digest, int(length))))
    if not any(path.endswith(".dsc") for path, _, _ in result) or len(result) < 2:
        raise ValueError("The vendor source record is incomplete")
    return result


def plan(p, directory, fetch=True):
    if fetch:
        download(p.key, directory / "upstream-key")
        download(f"{p.base}/dists/{p.suite}/InRelease", directory / "InRelease")
    hashes = signed_release(p, directory)
    packages_path = index_path(hashes, f"{p.component}/binary-amd64/Packages")
    if fetch:
        download(f"{p.base}/dists/{p.suite}/{packages_path}", directory / "Packages.index",
                 expected=hashes[packages_path])
    packages = select_packages(p, index_rows(directory / "Packages.index", packages_path, hashes[packages_path]))
    return hashes, packages


def bundle_manifest(p, directory, packages):
    rows = [{"name": r["Package"], "version": r["Version"], "asset": package_asset(r),
             "sha256": r["SHA256"]} for r in packages]
    stamp = hashlib.sha256(json.dumps(rows, sort_keys=True).encode() +
                           (directory / "InRelease").read_bytes()).hexdigest()[:16]
    return {"schema": 1, "family": p.family, "major": p.major, "codename": p.codename,
            "architecture": "amd64", "release_tag": p.prefix + stamp, "packages": rows}


def build(p, directory):
    if p.family not in PUBLIC_ENABLED or not p.sources:
        raise ValueError(f"Public binary packaging is blocked for {p.family}; run plan for signed metadata only")
    if directory.exists() and (directory.is_symlink() or any(directory.iterdir())):
        raise ValueError("The output directory must be empty")
    directory.mkdir(parents=True, exist_ok=True)
    hashes, packages = plan(p, directory)
    source_path = index_path(hashes, f"{p.component}/source/Sources")
    download(f"{p.base}/dists/{p.suite}/{source_path}", directory / "Sources.index", expected=hashes[source_path])
    sources = source_matches(index_rows(directory / "Sources.index", source_path, hashes[source_path]), packages)
    source_map = {}
    for row in sources:
        for path, asset, expected in source_assets(row):
            download(f"{p.base}/{safe_path(path)}", directory / asset, MAX_ASSET, expected)
            source_map[asset] = {"upstream_path": path, "source": row["Package"],
                                 "version": row["Version"], "sha256": expected[0]}
    (directory / "SOURCE-MAP.json").write_text(json.dumps(source_map, indent=2, sort_keys=True) + "\n")
    for row in packages:
        file = directory / package_asset(row)
        download(f"{p.base}/{safe_path(row['Filename'])}", file, MAX_ASSET, expected_deb(row))
        verify_deb(file, row)
    manifest = bundle_manifest(p, directory, packages)
    (directory / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    print(manifest["release_tag"])


def api_get(url, target):
    download(url, target)
    return json.loads(target.read_text())


def get_release(p, dest, tag=None):
    root = f"https://api.github.com/repos/{REPO}/releases"
    if tag:
        if not tag.startswith(p.prefix) or not TOKEN.fullmatch(tag):
            raise ValueError("Release tag does not match the requested database/Ubuntu version")
        entries = [api_get(f"{root}/tags/{tag}", dest / "api.json")]
    else:
        entries = []
        for page in range(1, 21):
            response = api_get(f"{root}?per_page=100&page={page}", dest / "api.json")
            entries.extend(response)
            if any(not entry["draft"] and not entry["prerelease"] and entry["tag_name"].startswith(p.prefix)
                   for entry in response) or len(response) < 100:
                break
    chosen = next((r for r in entries if not r["draft"] and not r["prerelease"]
                   and r["tag_name"].startswith(p.prefix) and (not tag or r["tag_name"] == tag)), None)
    if chosen is None:
        raise ValueError("No compatible published database bundle. See docs/fa/databases.md")
    tag = chosen["tag_name"]
    if not TOKEN.fullmatch(tag):
        raise ValueError("Unexpected Release tag")
    assets = {asset["name"] for asset in chosen["assets"]}
    def pull(name, cap=MAX_META, expected=None):
        if name not in assets or not TOKEN.fullmatch(name):
            raise ValueError(f"Required Release asset is missing: {name}")
        download(f"https://github.com/{REPO}/releases/download/{tag}/{name}", dest / name, cap, expected)
    for name in ("upstream-key", "InRelease", "Packages.index", "manifest.json"):
        pull(name)
    return tag, pull


def os_codename():
    data = {}
    for line in Path("/etc/os-release").read_text().splitlines():
        key, sep, value = line.partition("=")
        if sep:
            data[key] = value.strip("'\"")
    codename = data.get("VERSION_CODENAME")
    if (data.get("ID") != "ubuntu" or DISTROS.get(codename) != data.get("VERSION_ID")
            or run("dpkg", "--print-architecture", capture=True).stdout.strip() != "amd64"):
        raise ValueError("Requires Ubuntu 22.04, 24.04, or 26.04 on amd64")
    return codename


def validate_fresh_host(port=None):
    # Deliberately refuse upgrade or coexistence in this bootstrap installer.
    status = run("dpkg-query", "-W", "-f=${db:Status-Status} ${Package}\n", capture=True).stdout
    installed = [line.split()[1] for line in status.splitlines() if line.startswith("installed ")]
    if any(re.match(r"^(?:(?:mysql|mysql-community|mariadb)-server(?:$|-)|(?:mysql|mariadb|percona)-.*server|"
                    r"postgresql-\d+$|redis-server$|valkey-server$|mongodb(?:-org)?-server$)", p)
           for p in installed):
        raise ValueError("A database server is installed. Fresh-host installer refuses automatic upgrade or replacement")
    for path in ("/var/lib/mysql", "/var/lib/postgresql", "/var/lib/redis", "/var/lib/valkey", "/var/lib/mongodb"):
        root = Path(path)
        if root.is_symlink() or (root.exists() and (not root.is_dir() or any(root.iterdir()))):
            raise ValueError(f"Existing database state at {path}; back up and use a separate migration plan")

    if port:
        with socket.socket() as connection:
            try:
                connection.bind(("0.0.0.0", port))
            except OSError as exc:
                raise ValueError(f"Database port {port} is already in use; no changes made") from exc


def validate_update_host(p, packages):
    """Only permit same-family, same-major PATCH upgrades, never migrations."""
    if p.family not in {"postgresql", "mariadb"}:
        raise ValueError("Database update not available for this family")
    pkg = p.packages[0]
    previous = run("dpkg-query", "-W", "-f=${Version}", pkg, capture=True).stdout.strip()
    if not previous or not re.match(re.escape(p.major) + r"[.]", previous.split(":", 1)[-1]):
        raise ValueError(f"{pkg} is not installed at requested major {p.major}; use a reviewed migration plan")
    match = next((r for r in packages if r["Package"] == pkg), None)
    if not match:
        raise ValueError("Signed bundle lacks requested server package")
    if newer(previous, match["Version"]):
        raise ValueError(f"Downgrade prohibited: {previous} -> {match['Version']}")
    print(f"Same-branch patch upgrade: {pkg} {previous} -> {match['Version']}", flush=True)
    print("WARNING: Database update can restart the running server and is NOT automatically reversible.", flush=True)


def install(p, directory, from_dir=None, tag=None, verify_only=False, upgrade=False):
    if p.family not in PUBLIC_ENABLED:
        raise ValueError(f"{p.family} publication is gated; no vendor fallback can hide that")
    if from_dir is None:
        tag, pull = get_release(p, directory, tag)
    else:
        # Make private verified copies; do not install from a user-writable source path.
        def pull(name, cap=MAX_META, expected=None):
            origin = from_dir / name
            if not origin.is_file() or origin.is_symlink() or origin.stat().st_size > cap:
                raise ValueError(f"Missing, unsafe or oversized bundle asset: {name}")
            shutil.copyfile(origin, directory / name)
        for name in ("upstream-key", "InRelease", "Packages.index", "manifest.json"):
            pull(name)
    _, packages = plan(p, directory, fetch=False)
    manifest = bundle_manifest(p, directory, packages)
    if json.loads((directory / "manifest.json").read_text()) != manifest or (tag and tag != manifest["release_tag"]):
        raise ValueError("Bundle manifest does not describe the verified upstream matrix entry")
    binaries = []
    for row in packages:
        name = package_asset(row)
        pull(name, MAX_ASSET, expected_deb(row))
        file = directory / name
        verify_deb(file, row)
        if not verify_only:
            file.chmod(0o644)
        binaries.append(str(file))
    print("Verified against pinned vendor signature and APT package digests:", manifest["release_tag"], flush=True)
    if verify_only:
        return
    if upgrade:
        validate_update_host(p, packages)
    else:
        validate_fresh_host(5432 if p.family == "postgresql" else 3306)
    run("apt-get", "-o", "Acquire::Retries=3", "-o", "Acquire::https::Timeout=30",
        "update", "--error-on=any")
    opts = ("apt-get", "-o", "DPkg::Lock::Timeout=60", "--no-remove", "--no-install-recommends")
    proposed = run(*opts, "-s", "install", *binaries, capture=True).stdout
    if re.search(r"^Remv ", proposed, re.M):
        raise ValueError("APT would remove an existing package; install rejected")
    # Fresh-host guard already rejects database server/data conflicts. Upgrading
    # base OS dependency packages on a clean disposable host is permitted.
    # APT --no-remove keeps unrelated package removal forbidden.
    run(*opts, "install", "-y", *binaries)
    if upgrade:
        updated = run("dpkg-query", "-W", "-f=${Version}", p.packages[0], capture=True).stdout.strip()
        desired = next(row["Version"] for row in packages if row["Package"] == p.packages[0])
        if updated != desired:
            raise ValueError(f"Installed database version mismatch: expected {desired}, found {updated}")
        print(f"Database package patch update complete: {updated}. Check service, data and application health.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("plan", "build", "install", "update"))
    parser.add_argument("family", choices=SUPPORTED)
    parser.add_argument("major")
    parser.add_argument("--codename", choices=DISTROS)
    parser.add_argument("--dir", type=Path)
    parser.add_argument("--from-dir", type=Path)
    parser.add_argument("--release-tag")
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--backup-confirmed", action="store_true")
    parser.add_argument("--allow-service-restart", action="store_true")
    args = parser.parse_args()
    if args.action in {"install", "update"} and not args.verify_only and (os.geteuid() != 0 or args.codename):
        parser.error("Live install requires sudo and detects Ubuntu codename automatically")
    if args.action == "update" and not args.verify_only and not (
        args.backup_confirmed and args.allow_service_restart
    ):
        parser.error("Database patch updates require --backup-confirmed and --allow-service-restart")
    p = profile(args.family, args.major, args.codename or os_codename())
    if args.action == "build":
        if not args.dir:
            parser.error("build requires --dir")
        build(p, args.dir)
    else:
        with tempfile.TemporaryDirectory(prefix="ivps-db-") as work:
            folder = Path(work)
            if args.action in {"install", "update"} and not args.verify_only:
                folder.chmod(0o755)  # allow the _apt user to read verified public DEBs
            if args.action == "plan":
                _, packages = plan(p, folder)
                for r in packages:
                    print(r["Package"], r["Version"], r["Architecture"])
            else:
                install(p, folder, args.from_dir, args.release_tag, args.verify_only, upgrade=(args.action == "update"))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as error:
        print(f"Database mirror stopped: {error}", file=sys.stderr)
        raise SystemExit(1)
