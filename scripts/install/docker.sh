#!/usr/bin/env bash
set -Eeuo pipefail

bundle=""
if (( $# != 0 )); then
  [[ $# == 2 && "$1" == --from-dir && -d "$2" ]] || {
    echo 'Usage: installer.sh [--from-dir DIRECTORY]' >&2; exit 2;
  }
  bundle="$(cd -- "$2" && pwd -P)"
fi
copy_asset() {
  local name="$1"
  [[ -f "$bundle/$name" && ! -L "$bundle/$name" ]] || {
    echo "Missing or nonregular bundle asset: $name" >&2; return 1;
  }
  cp -- "$bundle/$name" "$work/$name"
}
# Require exactly the expected filenames before sha256sum reads any pathname.
verify_hash_list() (
  cd "$work"
  local actual expected
  if [[ -n "${IVPS_SHA256SUMS_DIGEST:-}" ]]; then
    [[ "$IVPS_SHA256SUMS_DIGEST" =~ ^[0-9a-f]{64}$ ]] || exit 1
    printf '%s  SHA256SUMS\n' "$IVPS_SHA256SUMS_DIGEST" | sha256sum --strict -c -
  fi
  actual="$(LC_ALL=C awk '
    length($1) != 64 || $1 ~ /[^0-9a-f]/ || NF != 2 || $2 !~ /^[A-Za-z0-9.+_:-]+$/ {bad=1}
    {print $2}
    END {exit bad}
  ' SHA256SUMS | LC_ALL=C sort)"
  expected="$(printf '%s\n' "$@" | LC_ALL=C sort)"
  [[ "$actual" == "$expected" ]] || { echo 'Unexpected checksum asset set' >&2; exit 1; }
  sha256sum -c SHA256SUMS --strict
)

# Download complete Release assets. Do not execute when GitHub Release downloads are unavailable.
umask 022
REPO='mohammadhejazirad/iran-vps-packages'
RELEASE_TAG="${RELEASE_TAG:-}"
[[ "$EUID" -eq 0 ]] || { echo 'Please run with sudo' >&2; exit 2; }
[[ -r /etc/os-release ]] || exit 2
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble ]] || { echo 'Only Ubuntu 24.04 noble is supported' >&2; exit 2; }
[[ "$(dpkg --print-architecture)" == amd64 ]] || { echo 'Only amd64 is supported' >&2; exit 2; }
for cmd in jq sha256sum dpkg-deb apt-get flock systemctl; do command -v "$cmd" >/dev/null || { echo "Missing $cmd; install it from Ubuntu repository" >&2; exit 2; }; done
[[ -n "$bundle" ]] || command -v curl >/dev/null || { echo "Missing curl" >&2; exit 2; }
exec 9>/var/lock/iran-vps-docker-install.lock
flock -n 9 || { echo 'Another installation is in progress' >&2; exit 2; }
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
api="https://api.github.com/repos/$REPO/releases"
valid_tag() { [[ "$1" =~ ^docker-noble-amd64-[A-Za-z0-9._-]+$ ]]; }
if [[ -n "$bundle" ]]; then
  copy_asset manifest.json
  tag="$(jq -er '.release_tag | strings' "$work/manifest.json")"
  [[ -z "$RELEASE_TAG" || "$RELEASE_TAG" == "$tag" ]] || exit 1
  shopt -s nullglob
  asset_names=()
  for f in "$bundle"/*.deb; do asset_names+=("${f##*/}"); done
  shopt -u nullglob
else
  url="$api?per_page=100"
  if [[ -n "$RELEASE_TAG" ]]; then
    valid_tag "$RELEASE_TAG" || exit 2
    url="$api/tags/$RELEASE_TAG"
  fi
  curl --proto '=https' --tlsv1.2 --fail --retry 4 --connect-timeout 15 --max-time 120 "$url" -o "$work/release.json"
  if [[ -z "$RELEASE_TAG" ]]; then
    jq -ce '[.[] | select((.tag_name|startswith("docker-noble-amd64-")) and (.draft==false) and (.prerelease==false))] | sort_by(.published_at) | last // empty' \
      "$work/release.json" > "$work/selected.json"
    mv "$work/selected.json" "$work/release.json"
  fi
  tag="$(jq -er 'select(.draft==false and .prerelease==false and (.assets|length==7)) | .tag_name' "$work/release.json")"
  [[ -z "$RELEASE_TAG" || "$RELEASE_TAG" == "$tag" ]] || exit 1
  mapfile -t asset_names < <(jq -r '.assets[].name' "$work/release.json")
fi
valid_tag "$tag" || exit 2
download_asset() {
  local name="$1" asset_url
  if [[ -n "$bundle" ]]; then copy_asset "$name"; return; fi
  asset_url="$(jq -er --arg name "$name" '
    [.assets[] | select(.name==$name)|.browser_download_url] | if length==1 then .[0] else empty end
  ' "$work/release.json")"
  [[ "$asset_url" == "https://github.com/$REPO/releases/download/$tag/$name" ]] || exit 1
  curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fLsS --retry 4 --connect-timeout 20 --max-time 600 \
    "$asset_url" -o "$work/$name"
}
packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
names=()
for pkg in "${packages[@]}"; do
  # Treat package IDs as literal names (containerd.io contains a dot).
  candidates=()
  for f in "${asset_names[@]}"; do
    [[ "$f" == "${pkg}_"* && "${f#"${pkg}_"}" =~ ^[A-Za-z0-9.+:~-]+_amd64[.]deb$ ]] || continue
    candidates+=("$f")
  done
  [[ "${#candidates[@]}" -eq 1 ]] || { echo "Expected exactly one $pkg deb asset" >&2; exit 1; }
  names+=("${candidates[0]}")
done
[[ -z "$bundle" || "${#asset_names[@]}" -eq 5 ]] || { echo 'Unexpected .deb in bundle' >&2; exit 1; }
for name in SHA256SUMS manifest.json "${names[@]}"; do download_asset "$name"; done
verify_hash_list "${names[@]}"
cd "$work"
jq -e --arg tag "$tag" '.schema==1 and .package=="docker" and .release_tag==$tag
  and .ubuntu_codename=="noble" and .architecture=="amd64"
  and .repository=="https://download.docker.com/linux/ubuntu"' manifest.json >/dev/null
for i in "${!packages[@]}"; do
  [[ "$(dpkg-deb -f "${names[i]}" Package)" == "${packages[i]}" ]] || exit 1
  [[ "$(dpkg-deb -f "${names[i]}" Architecture)" == amd64 ]] || exit 1
done
[[ "$(dpkg-deb -f "${names[0]}" Version)" == "$(jq -er '.docker_engine_version' manifest.json)" ]] || exit 1
export LC_ALL=C
# Abort on unexpected removals. The administrator decides how to resolve conflicts.
apt-get -s install -y ./*.deb > "$work/apt-plan.txt"
if grep -q '^Remv ' "$work/apt-plan.txt"; then
  cat "$work/apt-plan.txt" >&2
  echo 'APT wants to remove existing packages; aborting.' >&2
  exit 1
fi
apt-get --no-remove install -y ./*.deb
systemctl enable --now docker
docker version
docker compose version
docker buildx version
