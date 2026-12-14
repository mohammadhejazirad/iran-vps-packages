#!/usr/bin/env python3
"""Mirror allowlisted stable PECL source with verified package metadata.

PECL does not sign all releases. The trust origin is HTTPS to pecl.php.net,
plus the archive digest recorded in our GitHub Release and runtime build tests.
The artifact must NEVER be described as GPG-signed upstream.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import sys
import tarfile
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

MAX_TARBALL = 80 * 1024 * 1024
REPO_ROOT = Path(__file__).resolve().parents[2]
NAME = re.compile(r"[a-z][a-z0-9_]{1,39}\Z")
VERSION = re.compile(r"[0-9]+(?:\.[0-9]+){1,3}\Z")


def fetch(url, limit):
    p = urllib.parse.urlsplit(url)
    if p.scheme != "https" or p.hostname != "pecl.php.net" or p.username:
        raise ValueError(f"Untrusted PECL URL: {url}")

    class Redirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            target = urllib.parse.urlsplit(newurl)
            if target.scheme != "https" or target.hostname != "pecl.php.net":
                raise ValueError(f"Untrusted PECL redirect: {target.hostname}")
            return super().redirect_request(req, fp, code, msg, headers, newurl)

    opener = urllib.request.build_opener(Redirect())
    with opener.open(
        urllib.request.Request(url, headers={"User-Agent": "iran-vps-packages/pecl-source-mirror"}),
        timeout=90,
    ) as response:
        payload = response.read(limit + 1)
    if not payload or len(payload) > limit:
        raise ValueError("Empty or oversized PECL response")
    return payload


def validate_archive(raw, name, version):
    """Check all tar members before any installer extracts them."""
    import io
    expected_root = f"{name}-{version}"
    package_xml = None
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        members = archive.getmembers()
        if len(members) > 40000:
            raise ValueError("Unreasonably large PECL archive")
        for member in members:
            path = PurePosixPath(member.name)
            parts = path.parts
            if (not parts or path.is_absolute() or ".." in parts or
                    not (parts[0] == expected_root or member.name == "package.xml")):
                raise ValueError(f"Unsafe PECL package path: {member.name}")
            if not (member.isfile() or member.isdir()):
                raise ValueError(f"PECL archive contains unsafe link/special member: {member.name}")
            if member.size > MAX_TARBALL:
                raise ValueError("Oversized member")
            if member.name == "package.xml":
                package_xml = archive.extractfile(member).read(2 * 1024 * 1024 + 1)
        if not any(member.name == f"{expected_root}/config.m4" for member in members):
            raise ValueError("PECL source is missing config.m4")
    if not package_xml or len(package_xml) > 2 * 1024 * 1024:
        raise ValueError("PECL archive lacks package.xml")
    root = ET.fromstring(package_xml)
    def value(selector):
        item = root.find(selector)
        return item.text.strip() if item is not None and item.text else None
    declared_name = value("./{*}name") or value("./name")
    declared_version = value("./{*}version/{*}release") or value("./version/release")
    if (declared_name or "").lower() != name or declared_version != version:
        raise ValueError("PECL package metadata name/version mismatch")
    minimum = value("./{*}dependencies/{*}required/{*}php/{*}min")
    maximum = value("./{*}dependencies/{*}required/{*}php/{*}max")
    return {
        "name": declared_name, "version": declared_version,
        "php_min": minimum, "php_max": maximum,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=REPO_ROOT / "data/php-extensions.json")
    args = parser.parse_args()
    name = args.name.lower()
    if not NAME.fullmatch(name):
        parser.error("Invalid extension name")
    catalog = json.loads(args.catalog.read_text())
    if catalog.get("schema") != 1 or name not in catalog["extensions"]:
        parser.error("Extension is not allowlisted")
    if catalog["extensions"][name].get("tier") == "experimental":
        parser.error("Experimental extension is gated until repeatable build tests pass")

    try:
        latest = fetch(f"https://pecl.php.net/rest/r/{name}/stable.txt", 1024).decode().strip()
    except urllib.error.HTTPError:
        # PECL still uses mixed-case package identifiers for a few releases.
        canonical = {"apcu": "APCu"}.get(name, name)
        latest = fetch(f"https://pecl.php.net/rest/r/{canonical}/stable.txt", 1024).decode().strip()
    if not VERSION.fullmatch(latest):
        # A PECL entry such as igbinary-3.2.17RC1 may be wrongly marked
        # "stable". Never promote a release candidate to production.
        rows = ET.fromstring(fetch(f"https://pecl.php.net/rest/r/{name}/allreleases.xml", 2*1024*1024))
        candidates = []
        for record in rows.findall(".//{*}r"):
            ver = record.find("{*}v")
            state = record.find("{*}s")
            if (ver is not None and state is not None and
                    (state.text or "").strip() == "stable" and
                    VERSION.fullmatch((ver.text or "").strip())):
                candidates.append((tuple(map(int, ver.text.strip().split("."))), ver.text.strip()))
        if not candidates:
            raise ValueError(f"Upstream has no strict numeric stable release for {name}")
        latest = sorted(candidates)[-1][1]
    filename = f"{name}-{latest}.tgz"
    url = f"https://pecl.php.net/get/{filename}"
    raw = fetch(url, MAX_TARBALL)
    package = validate_archive(raw, name, latest)
    if args.out.exists() and (args.out.is_symlink() or any(args.out.iterdir())):
        raise ValueError("Output directory must be empty")
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / filename).write_bytes(raw)
    digest = hashlib.sha256(raw).hexdigest()
    manifest = {
        "schema": 1, "family": "pecl-source", "name": name, "version": latest,
        "state": "stable", "upstream_url": url, "filename": filename,
        "source_sha256": digest, "size": len(raw), "release_tag": f"pecl-{name}-{latest}",
        "php_min": package["php_min"], "php_max": package["php_max"],
        "signature": "upstream-https-no-independent-gpg-signature",
    }
    (args.out / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    with (args.out / "SHA256SUMS").open("w") as stream:
        for path in (filename, "manifest.json"):
            digest_file = hashlib.sha256((args.out / path).read_bytes()).hexdigest()
            stream.write(f"{digest_file}  {path}\n")
    print(f"Verified PECL stable metadata: {name} {latest}, sha256={digest}")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, tarfile.TarError, ET.ParseError,
            urllib.error.URLError) as error:
        print(f"PECL source mirror stopped: {error}", file=sys.stderr)
        raise SystemExit(1)
