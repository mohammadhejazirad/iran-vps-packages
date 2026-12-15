#!/usr/bin/env python3
"""Mirror upstream Node.js LTS and Go stable Linux archives; fail closed.

Node: verify upstream GPG-signed SHASUMS using a pinned release-keys Git commit
and explicit allowlist of active release signer primary fingerprints.
Go: checksum from go.dev official download JSON over HTTPS (no upstream GPG).
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import urllib.parse
import urllib.request

NODE_KEYS_COMMIT = "55afc97b126f104b8d265b4501f0b945230a33f0"
NODE_SIGNERS = {
    "5BE8A3F6C8A5C01D106C0AD820B1A390B168D356",
    "DD792F5973C6DE52C432CBDAC77ABFA00DDBF2B7",
    "890C08DB8579162FEE0DF9DB8BEAB4DFCF555EF4",
    "C82FA3AE1CBEDC6BE46B9360C43CEC45C17AB93C",
    "108F52B48DB57BB0CC439B2997B01419BD92F80A",
    "655F3B5C1FB3FA8D1A0CA6BDE4A7D232B936D2FD",
    "A363A499291CBBC940DD62E41F10027AF002F8B0",
}
MAX_DOWNLOAD = 155 * 1024 * 1024
ALLOWED_HOSTS = {"nodejs.org", "go.dev", "dl.google.com", "raw.githubusercontent.com"}


def download(url, max_bytes=MAX_DOWNLOAD):
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or parsed.hostname not in ALLOWED_HOSTS or parsed.username:
        raise ValueError(f"Untrusted upstream URL {url}")
    class SafeRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, redirected):
            p = urllib.parse.urlsplit(redirected)
            if p.scheme != "https" or p.hostname not in ALLOWED_HOSTS or p.username:
                raise ValueError(f"Untrusted download redirect {redirected}")
            return super().redirect_request(req, fp, code, msg, headers, redirected)
    opener = urllib.request.build_opener(SafeRedirect())
    with opener.open(
        urllib.request.Request(url, headers={"User-Agent": "ivps-mirror/1"}),
        timeout=120
    ) as response:
        payload = response.read(max_bytes + 1)
    if not payload or len(payload) > max_bytes:
        raise ValueError(f"Empty or oversized download: {url}")
    return payload


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def latest_node(major, out):
    index = json.loads(download("https://nodejs.org/dist/index.json", 10_000_000))
    matches = [
        r for r in index
        if re.fullmatch(rf"v{re.escape(major)}[.][0-9]+[.][0-9]+", str(r.get("version", "")))
        and r.get("lts") and "linux-x64" in r.get("files", [])
    ]
    if not matches:
        raise ValueError(f"No supported Node {major}.x LTS release")
    record = max(matches, key=lambda x: tuple(int(z) for z in x["version"][1:].split(".")))
    version = record["version"]
    base = f"https://nodejs.org/dist/{version}/"
    name = f"node-{version}-linux-x64.tar.xz"
    checksums_asc = download(base + "SHASUMS256.txt.asc", 2_000_000)
    ring_url = ("https://raw.githubusercontent.com/nodejs/release-keys/" +
                NODE_KEYS_COMMIT + "/gpg/pubring.kbx")
    keyring = download(ring_url, 3_000_000)
    asc_path = out / "SHASUMS256.txt.asc"
    keyring_path = out / "nodejs-pubring.kbx"
    asc_path.write_bytes(checksums_asc)
    keyring_path.write_bytes(keyring)
    result = subprocess.run(
        ["gpgv", "--status-fd", "1", "--keyring", str(keyring_path),
         "--output", str(out / "SHASUMS256.txt"), str(asc_path)],
        capture_output=True, text=True, timeout=30
    )
    if result.returncode:
        raise ValueError("Invalid upstream Node.js release GPG signature: " + result.stderr[-350:])
    allowed = False
    signer = None
    for line in result.stdout.splitlines():
        if line.startswith("[GNUPG:] VALIDSIG "):
            # Last field is primary fingerprint if a signing subkey was used.
            parts = line.split()
            signer = parts[-1].upper()
            allowed = signer in NODE_SIGNERS
    if not allowed:
        raise ValueError(f"Node.js was signed by an unapproved release key: {signer}")
    lines = (out / "SHASUMS256.txt").read_text().splitlines()
    matching = [l.split() for l in lines if l.endswith("  " + name)]
    if len(matching) != 1 or not re.fullmatch(r"[a-f0-9]{64}", matching[0][0]):
        raise ValueError("Target archive absent from signed checksums")
    tarball = download(base + name)
    if sha(tarball) != matching[0][0]:
        raise ValueError("Node.js archive hash mismatch against signed checksums")
    (out / name).write_bytes(tarball)
    return {
        "schema": 1, "family": "runtime", "product": "nodejs",
        "channel": major, "version": version.lstrip("v"), "filename": name,
        "archive_sha256": sha(tarball), "size": len(tarball),
        "source_url": base + name,
        "release_tag": f"runtime-nodejs-{major}-{version}-linux-amd64",
        "signature": "nodejs-upstream-gpg-verified",
        "node_release_signer": signer, "node_keys_commit": NODE_KEYS_COMMIT,
        "node_keyring_sha256": sha(keyring),
    }


def latest_go(channel, out):
    releases = json.loads(download("https://go.dev/dl/?mode=json", 12_000_000))
    choices = [
        r for r in releases if r.get("stable")
        and re.fullmatch(rf"go{re.escape(channel)}[.][0-9]+", r.get("version", ""))
    ]
    if not choices:
        raise ValueError("No matching official Go stable release")
    rec = max(choices, key=lambda r: int(r["version"].split(".")[-1]))
    filename = rec["version"] + ".linux-amd64.tar.gz"
    files = [x for x in rec["files"] if x.get("filename") == filename
             and x.get("os") == "linux" and x.get("arch") == "amd64" and x.get("kind") == "archive"]
    if len(files) != 1 or not re.fullmatch(r"[a-f0-9]{64}", files[0].get("sha256", "")):
        raise ValueError("Official Go JSON does not contain expected Linux tarball")
    url = "https://go.dev/dl/" + filename
    raw = download(url)
    if sha(raw) != files[0]["sha256"]:
        raise ValueError("Go archive checksum differs from official go.dev metadata")
    (out / filename).write_bytes(raw)
    return {
        "schema": 1, "family": "runtime", "product": "golang",
        "channel": channel, "version": rec["version"].removeprefix("go"),
        "filename": filename, "archive_sha256": sha(raw), "size": len(raw),
        "source_url": url,
        "release_tag": f"runtime-golang-{channel}-{rec['version']}-linux-amd64",
        "signature": "go-dev-https-metadata-sha256-no-independent-gpg",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("product", choices=("nodejs", "golang"))
    parser.add_argument("channel")
    parser.add_argument("--out", type=pathlib.Path, required=True)
    args = parser.parse_args()
    choices = {"nodejs": ("22", "24", "26"), "golang": ("1.26", "1.27")}
    if args.channel not in choices[args.product]:
        parser.error("Unsupported or EOL runtime branch")
    if args.out.exists() and (args.out.is_symlink() or any(args.out.iterdir())):
        parser.error("Output must be an empty directory")
    args.out.mkdir(parents=True, exist_ok=True)
    m = (latest_node(args.channel, args.out) if args.product == "nodejs"
         else latest_go(args.channel, args.out))
    (args.out / "manifest.json").write_text(json.dumps(m, sort_keys=True, indent=2) + "\n")
    files = [m["filename"], "manifest.json"]
    if args.product == "nodejs":
        files += ["SHASUMS256.txt.asc", "nodejs-pubring.kbx"]
    with (args.out / "SHA256SUMS").open("w") as sums:
        for name in files:
            sums.write(f"{sha((args.out / name).read_bytes())}  {name}\n")
    print("Source verified:", m["product"], m["version"], m["release_tag"])


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TimeoutError, subprocess.SubprocessError,
            urllib.error.URLError, json.JSONDecodeError) as err:
        print(f"IVPS runtime publisher refused: {err}", file=sys.stderr)
        raise SystemExit(1)
