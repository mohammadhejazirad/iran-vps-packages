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

# Isolate APT lists and candidate resolution from preconfigured runner sources.
apt_state="$(mktemp -d)"
trap 'rm -rf -- "$apt_state"' EXIT
chmod 0755 "$apt_state"
KEYFILE="$apt_state/docker.asc"
LISTFILE="$apt_state/docker.list"
mkdir -p "$apt_state/lists" "$OUT_DIR"
curl --proto '=https' --tlsv1.2 -fSL --retry 4 --connect-timeout 15 --max-time 120 https://download.docker.com/linux/ubuntu/gpg -o "$KEYFILE"
key_info="$(gpg --batch --show-keys --with-colons "$KEYFILE")"
[[ "$(awk -F: '$1=="pub"{n++} END{print n+0}' <<<"$key_info")" == 1 ]] || exit 1
fingerprint="$(awk -F: '$1=="fpr" && !seen++{print $10}' <<<"$key_info")"
[[ "$fingerprint" == 9DC858229FC7DD38854AE2D88D81803C0EBFCD88 ]] || { echo 'Unexpected Docker signing key fingerprint' >&2; exit 1; }
chmod 0644 "$KEYFILE"
printf 'deb [arch=amd64 signed-by=%s] https://download.docker.com/linux/ubuntu noble stable\n' "$KEYFILE" > "$LISTFILE"
apt_options=(-o "Dir::Etc::sourcelist=$LISTFILE" -o 'Dir::Etc::sourceparts=-'
  -o "Dir::State::lists=$apt_state/lists" -o 'Dir::State::status=/dev/null'
  -o 'Acquire::Retries=3')
export LC_ALL=C
apt-get "${apt_options[@]}" update --error-on=any -qq
packages=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
version="$(apt-cache "${apt_options[@]}" policy docker-ce | awk '/Candidate:/ {print $2; exit}')"
[[ -n "$version" && "$version" != '(none)' ]] || { echo 'No Docker Engine candidate' >&2; exit 1; }
# Download packages individually using APT's official package metadata and hash checks.
cd "$OUT_DIR"
for pkg in "${packages[@]}"; do
  candidate="$(apt-cache "${apt_options[@]}" policy "$pkg" | awk '/Candidate:/ {print $2; exit}')"
  [[ -n "$candidate" && "$candidate" != '(none)' ]] || { echo "Missing package candidate: $pkg" >&2; exit 1; }
  if [[ "${CATALOG_ONLY:-0}" == 1 ]]; then
    printf '%s\t%s\n' "$pkg" "$candidate"
    continue
  fi
  apt-get "${apt_options[@]}" download "$pkg=$candidate"
done
[[ "${CATALOG_ONLY:-0}" != 1 ]] || exit 0
for pkg in "${packages[@]}"; do
  files=("${pkg}"_*.deb)
  [[ "${#files[@]}" -eq 1 && -f "${files[0]}" ]] || { echo "Expected exactly one package for $pkg" >&2; exit 1; }
  [[ "$(dpkg-deb -f "${files[0]}" Package)" == "$pkg" ]] || exit 1
  [[ "$(dpkg-deb -f "${files[0]}" Architecture)" == amd64 ]] || exit 1
done
# GitHub Releases rewrites reserved characters such as %3a and ~ in asset names.
# Name archives from the authenticated Debian control metadata using an
# ASCII-safe version component BEFORE checksums and upload. Preserve the
# package's real Version field inside the .deb; never rewrite package bytes.
for original in ./*.deb; do
  package_name="$(dpkg-deb -f "$original" Package)"
  package_version="$(dpkg-deb -f "$original" Version)"
  package_arch="$(dpkg-deb -f "$original" Architecture)"
  [[ "$package_name" =~ ^[a-z0-9][a-z0-9.+-]*$ ]] || exit 1
  [[ "$package_version" =~ ^[A-Za-z0-9.:~+%-]+$ ]] || exit 1
  [[ "$package_arch" == amd64 || "$package_arch" == all ]] || exit 1
  safe_version="$(printf '%s' "$package_version" | sed 's/[^A-Za-z0-9.+-]/-/g')"
  safe_name="${package_name}_${safe_version}_${package_arch}.deb"
  if [[ "$original" != "./$safe_name" ]]; then
    [[ ! -e "$safe_name" ]] || { echo "Refusing filename collision: $safe_name" >&2; exit 1; }
    mv -- "$original" "$safe_name"
  fi
done
# Fail closed if a future archive name would be rewritten by GitHub.
for archive in ./*.deb; do
  [[ "${archive#./}" =~ ^[A-Za-z0-9._+-]+$ ]] || { echo "Unsafe asset filename: $archive" >&2; exit 1; }
done
sha256sum -- *.deb > SHA256SUMS
sha256sum -c SHA256SUMS
# Tag changes even when an ancillary Docker plugin updates without Engine version changing.
checksum_id="$(sha256sum SHA256SUMS | awk '{print $1}' | cut -c1-12)"
jq -n --arg checksum_id "$checksum_id" --arg repo 'https://download.docker.com/linux/ubuntu' --arg codename "$CODENAME" --arg architecture "$ARCH" --arg version "$version" --arg tag "docker-noble-amd64-$(printf %s "$version" | tr -c 'A-Za-z0-9._-' '_')-$checksum_id" '{schema:1,package:"docker",repository:$repo,ubuntu_codename:$codename,architecture:$architecture,docker_engine_version:$version,release_tag:$tag,checksum_id:$checksum_id}' > manifest.json
printf 'VERSION_TAG=%s\n' "$(jq -r '.release_tag' manifest.json)" >> "${GITHUB_ENV:-/dev/null}"
printf 'Generated %s\n' "$OUT_DIR"
