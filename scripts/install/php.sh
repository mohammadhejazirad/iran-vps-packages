#!/usr/bin/env bash
# Install a curated PHP/Laravel profile from verified GitHub Release assets.
set -Eeuo pipefail
REPO='mohammadhejazirad/iran-vps-packages'
PHP_MINOR="${PHP_MINOR:-8.4}"
[[ "$PHP_MINOR" =~ ^8\.(4|5)$ ]] || { echo 'PHP_MINOR must be 8.4 or 8.5' >&2; exit 2; }
[[ "$EUID" -eq 0 ]] || { echo 'Run with sudo/root.' >&2; exit 2; }
[[ -r /etc/os-release ]] || exit 2
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble && "$(dpkg --print-architecture)" == amd64 ]] || {
  echo 'Only Ubuntu 24.04 amd64 is supported by this package mirror.' >&2; exit 2;
}
for cmd in curl jq sha256sum dpkg-deb apt-get flock; do command -v "$cmd" >/dev/null || exit 2; done
exec 9>/var/lock/ivps-php-install.lock
flock -n 9 || { echo 'Another PHP install is running' >&2; exit 2; }
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
prefix="php$(tr -d . <<< "$PHP_MINOR")-noble-amd64-"
curl --proto '=https' --tlsv1.2 -fL --retry 4 --connect-timeout 20 --max-time 120 \
  "https://api.github.com/repos/$REPO/releases?per_page=100" -o "$work/releases.json"
tag="$(jq -er --arg prefix "$prefix" \
  '[.[] | select(.draft==false and .prerelease==false and (.tag_name|startswith($prefix)))]
   | sort_by(.published_at) | reverse | .[0].tag_name // empty' "$work/releases.json")" || {
  echo 'No published PHP release. Open GitHub Actions > Sync PHP Packages.' >&2; exit 1;
}
[[ "$tag" =~ ^php8(4|5)-noble-amd64-[A-Za-z0-9._-]+$ ]] || exit 1
jq --arg tag "$tag" '[.[] | select(.tag_name==$tag)] | .[0]' "$work/releases.json" > "$work/release.json"
for name in SHA256SUMS manifest.json; do
  url="$(jq -er --arg name "$name" \
    '[.assets[] | select(.name==$name) | .browser_download_url] | if length==1 then .[0] else empty end' \
    "$work/release.json")"
  [[ "$url" == "https://github.com/$REPO/releases/download/$tag/"* ]] || exit 1
  curl --proto '=https' --tlsv1.2 -fL --retry 4 --connect-timeout 20 --max-time 180 "$url" -o "$work/$name"
done
jq -e --arg tag "$tag" --arg php "$PHP_MINOR" \
  '.schema==1 and .family=="php" and .release_tag==$tag and .php_minor==$php
   and .ubuntu_codename=="noble" and .architecture=="amd64"
   and (.included_packages|type=="array" and length>=10)' "$work/manifest.json" >/dev/null || exit 1
# Allow only package filenames present in SHA256SUMS and exact Release assets.
mapfile -t names < <(awk '{print $2}' "$work/SHA256SUMS")
[[ "${#names[@]}" -ge 10 ]] || exit 1
declare -A seen=()
for name in "${names[@]}"; do
  [[ "$name" =~ ^[a-zA-Z0-9.+-]+_[a-zA-Z0-9.:~+%-]+_(amd64|all)\.deb$ ]] || exit 1
  [[ -z "${seen[$name]:-}" ]] || exit 1
  seen["$name"]=1
  url="$(jq -er --arg name "$name" \
    '[.assets[] | select(.name==$name) | .browser_download_url] | if length==1 then .[0] else empty end' \
    "$work/release.json")"
  [[ "$url" == "https://github.com/$REPO/releases/download/$tag/"* ]] || exit 1
  curl --proto '=https' --tlsv1.2 -fL --retry 4 --connect-timeout 20 --max-time 900 "$url" -o "$work/$name"
done
(cd "$work" && sha256sum -c SHA256SUMS)
mapfile -t expected_pkgs < <(jq -r '.included_packages[]' "$work/manifest.json")
[[ "${#names[@]}" -eq "${#expected_pkgs[@]}" ]] || exit 1
for pkg in "${expected_pkgs[@]}"; do
  matches=0
  for name in "${names[@]}"; do
    [[ "$(dpkg-deb -f "$work/$name" Package)" != "$pkg" ]] || matches=$((matches+1))
  done
  [[ "$matches" -eq 1 ]] || { echo "Wrong package set: $pkg" >&2; exit 1; }
done
for name in "${names[@]}"; do
  pkgarch="$(dpkg-deb -f "$work/$name" Architecture)"
  [[ "$pkgarch" == amd64 || "$pkgarch" == all ]] || exit 1
done
cd "$work"
# APT retains responsibility for Ubuntu OS dependencies; no insecure repositories are added.
export DEBIAN_FRONTEND=noninteractive
apt-get -s install --no-install-recommends ./*.deb > "$work/plan.txt"
if grep -q '^Remv ' "$work/plan.txt"; then
  cat "$work/plan.txt" >&2
  echo 'APT would remove existing packages; aborting.' >&2
  exit 1
fi
apt-get install -y --no-install-recommends ./*.deb
"php$PHP_MINOR" -v
if command -v systemctl >/dev/null; then systemctl --no-pager --full status "php${PHP_MINOR}-fpm" || true; fi
