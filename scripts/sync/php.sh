#!/usr/bin/env bash
# Fetch only selected PHP packages from signed Sury APT metadata on a clean Ubuntu runner.
set -Eeuo pipefail
CODENAME="${CODENAME:-noble}"
ARCH="${ARCH:-amd64}"
PHP_MINOR="${PHP_MINOR:-8.4}"
OUT_DIR="${OUT_DIR:-$PWD/dist/php}"
[[ "$CODENAME" == noble && "$ARCH" == amd64 && "$PHP_MINOR" =~ ^8\.(4|5)$ ]] || {
  echo 'Supported: Ubuntu noble/amd64, PHP 8.4 or 8.5 only' >&2; exit 2;
}
[[ "${EUID}" -eq 0 ]] || { echo 'Run on an isolated Ubuntu 24.04 GitHub runner as root' >&2; exit 2; }
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble ]] || exit 2
[[ "$(dpkg --print-architecture)" == amd64 ]] || exit 2
for cmd in apt-get apt-cache curl gpg dpkg-deb jq sha256sum; do command -v "$cmd" >/dev/null || exit 2; done
export DEBIAN_FRONTEND=noninteractive
KEYFILE=/etc/apt/keyrings/ivps-sury-php.gpg
LISTFILE=/etc/apt/sources.list.d/ivps-sury-php.sources
mkdir -p /etc/apt/keyrings "$OUT_DIR"
TMP_KEY="$(mktemp)"
trap 'rm -f "$TMP_KEY"' EXIT
curl --proto '=https' --tlsv1.2 -fSL --retry 4 --connect-timeout 20 --max-time 120 \
  https://packages.sury.org/php/apt.gpg -o "$TMP_KEY"
EXPECTED_FPR=15058500A0235D97F5D10063B188E2B695BD4743
ACTUAL_FPR="$(gpg --batch --show-keys --with-colons "$TMP_KEY" | awk -F: '$1=="fpr" {print $10; exit}')"
[[ "$ACTUAL_FPR" == "$EXPECTED_FPR" ]] || { echo 'Sury signing key fingerprint mismatch' >&2; exit 1; }
install -m 0644 "$TMP_KEY" "$KEYFILE"
cat > "$LISTFILE" <<SOURCE
Types: deb
URIs: https://packages.sury.org/php/
Suites: noble
Components: main
Architectures: amd64
Signed-By: $KEYFILE
SOURCE
# APT must verify signed InRelease metadata; never bypass signature checks.
apt-get update -qq
packages=(
  php-common
  "php${PHP_MINOR}-cli" "php${PHP_MINOR}-common" "php${PHP_MINOR}-fpm"
  "php${PHP_MINOR}-readline"
  "php${PHP_MINOR}-curl" "php${PHP_MINOR}-mbstring" "php${PHP_MINOR}-xml"
  "php${PHP_MINOR}-zip" "php${PHP_MINOR}-bcmath" "php${PHP_MINOR}-intl"
  "php${PHP_MINOR}-mysql" "php${PHP_MINOR}-pgsql" "php${PHP_MINOR}-sqlite3"
  "php${PHP_MINOR}-gd"
)
# Since PHP 8.5, OPcache is built into PHP itself (no php8.5-opcache
# package exists). PHP 8.4 still needs its separately packaged extension.
if [[ "$PHP_MINOR" == "8.4" ]]; then
  packages+=("php8.4-opcache")
fi
# Abort rather than silently publishing an incomplete Laravel PHP profile.
cd "$OUT_DIR"
for pkg in "${packages[@]}"; do
  # Source must be Sury. Ubuntu-provided dependencies remain at distro mirrors.
  candidate="$(apt-cache madison "$pkg" | awk -F '|' '$3 ~ /packages\.sury\.org\/php/ {gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2; exit}')"
  [[ -n "$candidate" && "$candidate" != '(none)' ]] || {
    echo "No Sury package for $pkg" >&2; exit 1;
  }
  apt-get download "$pkg=$candidate"
done
shopt -s nullglob
archives=(./*.deb)
[[ "${#archives[@]}" -eq "${#packages[@]}" ]] || { echo 'Incorrect number of package archives' >&2; exit 1; }
for pkg in "${packages[@]}"; do
  matches=()
  for archive in "${archives[@]}"; do
    [[ "$(dpkg-deb -f "$archive" Package)" != "$pkg" ]] || matches+=("$archive")
  done
  [[ "${#matches[@]}" -eq 1 ]] || { echo "Missing/duplicate package: $pkg" >&2; exit 1; }
  arch="$(dpkg-deb -f "${matches[0]}" Architecture)"
  [[ "$arch" == amd64 || "$arch" == all ]] || exit 1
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
php_version="$(dpkg-deb -f "$(find . -maxdepth 1 -name "php${PHP_MINOR}-cli_*.deb" -print -quit)" Version)"
safe_version="$(printf '%s' "$php_version" | tr -c 'A-Za-z0-9._-' '_')"
checksum_id="$(sha256sum SHA256SUMS | awk '{print $1}' | cut -c1-12)"
tag="php$(tr -d . <<< "$PHP_MINOR")-noble-amd64-$safe_version-$checksum_id"
jq -n --arg version "$php_version" --arg php "$PHP_MINOR" --arg tag "$tag" \
  --argjson packages "$(printf '%s\n' "${packages[@]}" | jq -R . | jq -s .)" \
  '{schema:1,family:"php",ubuntu_codename:"noble",architecture:"amd64",php_minor:$php,
    php_version:$version,release_tag:$tag,upstream:"https://packages.sury.org/php/",
    included_packages:$packages,dependencies:"Ubuntu packages supplied by the configured OS APT mirrors"}' \
  > manifest.json
printf 'PHP_RELEASE_TAG=%s\n' "$tag" >> "${GITHUB_ENV:-/dev/null}"
