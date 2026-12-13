"""Read-only comparison of current upstream metadata and published assets."""
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

releases = json.loads(Path(sys.argv[1]).read_text())
candidates = dict(line.split() for line in Path(sys.argv[2]).read_text().splitlines())
missing = []


def upstream_json(url):
    with urllib.request.urlopen(url, timeout=25) as response:
        return json.load(response)


def compare(tag, expected):
    matching = [r for r in releases if r["tag_name"] == tag]
    usable = any(
        sorted(asset["name"] for asset in release["assets"]) == sorted(expected)
        for release in matching
    )
    print(f"{tag}: {'published' if usable else 'missing or incomplete'}")
    if not usable:
        missing.append(tag)


docker = sorted(
    (r for r in releases if r["tag_name"].startswith("docker-noble-amd64-")),
    key=lambda r: r["published_at"], reverse=True,
)
expected_debs = {
    f"{key}_{re.sub(r'[^A-Za-z0-9.+-]', '-', version)}_amd64.deb"
    for key, version in candidates.items()
}
if not docker or {a["name"] for a in docker[0]["assets"]} != (
    expected_debs | {"SHA256SUMS", "manifest.json"}
):
    missing.append(f"Docker stable noble/amd64 {candidates}")
else:
    print(f"Docker: {docker[0]['tag_name']} matches signed APT candidates")

for minor in ("8.3", "8.4", "8.5"):
    version = upstream_json(f"https://www.php.net/releases/index.php?json&version={minor}")["version"]
    if not re.fullmatch(re.escape(minor) + r"\.[0-9]+", version):
        raise SystemExit(f"Unexpected PHP version: {version}")
    archive = f"php-{version}.tar.xz"
    compare(f"php-src-{version}", [archive, archive+".asc", "php-release-signer.asc", "manifest.json", "SHA256SUMS"])

composer = upstream_json("https://getcomposer.org/versions")
stable = next(entry["version"] for entry in composer["stable"] if entry["lts"] is False)
lts = next((entry["version"] for entry in composer.get("2.2", []) if entry["lts"] is True), None)
for channel, version in (("stable", stable), ("lts", lts)):
    if version is not None:
        if not re.fullmatch(r"2\.[0-9]+\.[0-9]+", version):
            raise SystemExit(f"Unexpected Composer version: {version}")
        compare(f"composer-{channel}-{version}", ["composer.phar", "composer.phar.asc", "manifest.json",
                                               "UPSTREAM-SHA256SUM", "SHA256SUMS"])
    else:
        print("Composer 2.2 LTS is absent from the upstream feed; check its current support policy.")

if missing:
    message = "Upstream artifacts not yet mirrored: " + "; ".join(missing)
    if os.environ.get("GITHUB_EVENT_NAME") == "pull_request":
        print(f"::warning::{message}")
    else:
        raise SystemExit(message)
