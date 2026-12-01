#!/usr/bin/env bash
set -Eeuo pipefail

# Produces a versioned set of vendor .deb files in $OUT_DIR.
CODENAME="${CODENAME:-noble}"
ARCH="${ARCH:-amd64}"
OUT_DIR="${OUT_DIR:-$PWD/dist}"
[[ "$CODENAME" == noble && "$ARCH" == amd64 ]] || { echo 'Only Ubuntu noble/amd64 is currently supported' >&2; exit 2; }
for cmd in apt-get apt-cache curl gpg dpkg-deb jq sha256sum; do command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 2; }; done
[[ "$EUID" -eq 0 ]] || { echo 'Run on a disposable Ubuntu 24.04 GitHub runner as root' >&2; exit 2; }
[[ "$(. /etc/os-release; echo "$ID:$VERSION_CODENAME")" == ubuntu:noble ]] || { echo 'Expected Ubuntu 24.04 (noble)' >&2; exit 2; }
[[ "$(dpkg --print-architecture)" == amd64 ]] || { echo 'Expected amd64 architecture' >&2; exit 2; }

KEYFILE=/etc/apt/keyrings/docker-iran-vps.asc
LISTFILE=/etc/apt/sources.list.d/docker-iran-vps.list
mkdir -p /etc/apt/keyrings "$OUT_DIR"
curl --proto '=https' --tlsv1.2 -fSL --retry 4 --connect-timeout 15 --max-time 120 https://download.docker.com/linux/ubuntu/gpg -o "$KEYFILE"
fingerprint="$(gpg --show-keys --with-colons "$KEYFILE" | awk -F: '$1=="fpr" {print $10;exit}')"
[[ "$fingerprint" == 9DC858229FC7DD38854AE2D88D81803C0EBFCD88 ]] || { echo 'Unexpected Docker signing key fingerprint' >&2; exit 1; }
chmod 0644 "$KEYFILE"
printf 'deb [arch=amd64 signed-by=%s] https://download.docker.com/linux/ubuntu noble stable\n' "$KEYFILE" > "$LISTFILE"
apt-get update -qq
packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
version="$(apt-cache policy docker-ce | awk '/Candidate:/ {print $2; exit}')"
[[ -n "$version" && "$version" != '(none)' ]] || { echo 'No Docker Engine candidate' >&2; exit 1; }
# Download packages individually using APT's official package metadata and hash checks.
cd "$OUT_DIR"
for pkg in "${packages[@]}"; do
  candidate="$(apt-cache policy "$pkg" | awk '/Candidate:/ {print $2; exit}')"
  [[ -n "$candidate" && "$candidate" != '(none)' ]] || { echo "Missing package candidate: $pkg" >&2; exit 1; }
  apt-get download "$pkg"
done
for pkg in "${packages[@]}"; do
  files=("${pkg}"_*.deb)
  [[ "${#files[@]}" -eq 1 && -f "${files[0]}" ]] || { echo "Expected exactly one package for $pkg" >&2; exit 1; }
  [[ "$(dpkg-deb -f "${files[0]}" Package)" == "$pkg" ]] || exit 1
  [[ "$(dpkg-deb -f "${files[0]}" Architecture)" == amd64 ]] || exit 1
done
sha256sum -- *.deb > SHA256SUMS
sha256sum -c SHA256SUMS
# Tag changes even when an ancillary Docker plugin updates without Engine version changing.
checksum_id="$(sha256sum SHA256SUMS | awk '{print $1}' | cut -c1-12)"
jq -n --arg checksum_id "$checksum_id" --arg repo 'https://download.docker.com/linux/ubuntu' --arg codename "$CODENAME" --arg architecture "$ARCH" --arg version "$version" --arg tag "docker-noble-amd64-$(printf %s "$version" | tr -c 'A-Za-z0-9._-' '_')-$checksum_id" '{schema:1,package:"docker",repository:$repo,ubuntu_codename:$codename,architecture:$architecture,docker_engine_version:$version,release_tag:$tag,checksum_id:$checksum_id}' > manifest.json
printf 'VERSION_TAG=%s\n' "$(jq -r '.release_tag' manifest.json)" >> "${GITHUB_ENV:-/dev/null}"
printf 'Generated %s\n' "$OUT_DIR"
