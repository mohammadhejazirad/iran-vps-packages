#!/usr/bin/env bash
set -Eeuo pipefail
# Download complete Release assets. Do not execute when GitHub Release downloads are unavailable.
REPO='mohammadhejazirad/iran-vps-packages'
RELEASE_TAG="${RELEASE_TAG:-}"
[[ "$EUID" -eq 0 ]] || { echo 'Please run with sudo' >&2; exit 2; }
[[ -r /etc/os-release ]] || exit 2
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble ]] || { echo 'Only Ubuntu 24.04 noble is supported' >&2; exit 2; }
[[ "$(dpkg --print-architecture)" == amd64 ]] || { echo 'Only amd64 is supported' >&2; exit 2; }
for cmd in curl jq sha256sum dpkg-deb apt-get flock; do command -v "$cmd" >/dev/null || { echo "Missing $cmd; install it from Ubuntu repository" >&2; exit 2; }; done
exec 9>/var/lock/iran-vps-docker-install.lock
flock -n 9 || { echo 'Another installation is in progress' >&2; exit 2; }
# Do not accept arbitrary repository host URLs via REPO variable.

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
api="https://api.github.com/repos/$REPO/releases"
if [[ -n "$RELEASE_TAG" ]]; then
  [[ "$RELEASE_TAG" =~ ^docker-noble-amd64-[A-Za-z0-9._-]+$ ]] || exit 2
  url="$api/tags/$RELEASE_TAG"
  curl --proto '=https' --tlsv1.2 --fail --location --retry 4 --connect-timeout 15 --max-time 120 "$url" -o "$work/release.json"
else
  # Support >100 shared PHP/PECL/DB snapshots. The selected Docker release
  # might otherwise disappear from the first GitHub Releases page.
  : > "$work/releases.ndjson"
  for page in {1..20}; do
    curl --proto '=https' --tlsv1.2 --fail --location --retry 4 --connect-timeout 15 --max-time 120 \
      "$api?per_page=100&page=$page" -o "$work/page.json"
    jq -e 'type == "array"' "$work/page.json" >/dev/null || exit 1
    jq -c '.[]' "$work/page.json" >> "$work/releases.ndjson"
    [[ "$(jq length "$work/page.json")" == 100 ]] || break
  done
  jq -s '[.[] | select((.tag_name|startswith("docker-noble-amd64-")) and (.draft==false) and (.prerelease==false))] | sort_by(.published_at) | reverse | .[0] // empty' "$work/releases.ndjson" > "$work/release.json"
fi
jq -e '.tag_name and (.assets|length>0) and (.draft==false)' "$work/release.json" >/dev/null || { echo 'No published Docker release found' >&2; exit 1; }
tag="$(jq -r '.tag_name' "$work/release.json")"
[[ "$tag" =~ ^docker-noble-amd64-[A-Za-z0-9._-]+$ ]] || exit 2
mapfile -t asset_names < <(jq -r '.assets[].name' "$work/release.json")
for mandatory in SHA256SUMS manifest.json; do
  printf '%s\n' "${asset_names[@]}" | grep -Fxq "$mandatory" || { echo "Missing release asset: $mandatory" >&2; exit 1; }
done
# Files are downloaded into a private staging directory. No untrusted filename is used in a path.
for pkg in docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; do
  mapfile -t candidates < <(printf '%s\n' "${asset_names[@]}" | grep -E "^${pkg}_[A-Za-z0-9.+:~%-]+_amd64[.]deb$" || true)
  [[ "${#candidates[@]}" -eq 1 ]] || { echo "Expected exactly one $pkg deb asset" >&2; exit 1; }
  name="${candidates[0]}"
  asset_url="$(jq -r --arg name "$name" '.assets[] | select(.name==$name) | .browser_download_url' "$work/release.json")"
  [[ "$asset_url" == "https://github.com/$REPO/releases/download/$tag/"* ]] || exit 1
  curl --proto '=https' --tlsv1.2 -fL --retry 4 --connect-timeout 20 --max-time 600 "$asset_url" -o "$work/$name"
done
for name in SHA256SUMS manifest.json; do
  asset_url="$(jq -r --arg name "$name" '.assets[] | select(.name==$name) | .browser_download_url' "$work/release.json")"
  [[ "$asset_url" == "https://github.com/$REPO/releases/download/$tag/"* ]] || exit 1
  curl --proto '=https' --tlsv1.2 -fL --retry 4 --connect-timeout 20 --max-time 120 "$asset_url" -o "$work/$name"
done
cd "$work"
# Check the SHA256SUMS file cannot reference unexpected paths.
mapfile -t checksum_names < <(awk '{print $2}' SHA256SUMS)
[[ "${#checksum_names[@]}" == 5 ]] || { echo 'Checksum listing must contain exactly five .deb files' >&2; exit 1; }
for name in "${checksum_names[@]}"; do
  [[ "$name" =~ ^(docker-ce|docker-ce-cli|containerd.io|docker-buildx-plugin|docker-compose-plugin)_[A-Za-z0-9.+:~%-]+_amd64[.]deb$ ]] || exit 1
  [[ -f "$name" ]] || exit 1
done
sha256sum -c SHA256SUMS
[[ "$(jq -r '.release_tag' manifest.json)" == "$tag" ]] || exit 1
[[ "$(jq -r '.ubuntu_codename' manifest.json)" == noble && "$(jq -r '.architecture' manifest.json)" == amd64 ]] || exit 1
for pkg in docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; do
  files=("${pkg}"_*.deb)
  [[ "${#files[@]}" == 1 ]] || exit 1
  [[ "$(dpkg-deb -f "${files[0]}" Package)" == "$pkg" ]] || exit 1
  [[ "$(dpkg-deb -f "${files[0]}" Architecture)" == amd64 ]] || exit 1
done
# Block downgrades even if the latest Release selection becomes stale.
for pkg in docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; do
  files=("${pkg}"_*.deb)
  new_version="$(dpkg-deb -f "${files[0]}" Version)"
  old_version="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null || true)"
  if [[ -n "$old_version" ]] && dpkg --compare-versions "$new_version" lt "$old_version"; then
    echo "Downgrade blocked: $pkg $old_version -> $new_version" >&2
    exit 1
  fi
done
# Abort on unexpected removals. The administrator decides how to resolve conflicts.
apt-get -s install -y ./*.deb > "$work/apt-plan.txt"
if grep -q '^Remv ' "$work/apt-plan.txt"; then
  cat "$work/apt-plan.txt" >&2
  echo 'APT wants to remove existing packages; aborting.' >&2
  exit 1
fi
apt-get install -y ./*.deb
systemctl enable --now docker
docker version
docker compose version
