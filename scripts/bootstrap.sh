#!/usr/bin/env bash
# Verified installer launcher for supported Ubuntu systems. Never edits APT sources.
set -Eeuo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
root_repo='mohammadhejazirad/iran-vps-packages'
docs="https://github.com/$root_repo/blob/main/docs/fa"
target="${1:-}"
[[ $# -ge 1 ]] || { echo "Usage: bootstrap.sh TARGET [--from-dir DIRECTORY]" >&2; exit 2; }
shift
local_dir=""
if (( $# != 0 )); then
  [[ $# == 2 && "$1" == --from-dir && -d "$2" ]] || {
    echo 'Usage: bootstrap.sh TARGET [--from-dir DIRECTORY]' >&2; exit 2;
  }
  local_dir="$(cd -- "$2" && pwd -P)"
fi
apt_names=()
child_args=()
case "$target" in
  docker) child=docker; apt_names=(jq) ;;
  php83|php84|php85)
    child=php; apt_names=(jq gnupg)
    export PHP_MINOR="8.${target:4:1}"
    ;;
  composer|composer-lts)
    child=composer; apt_names=(jq)
    if [[ "$target" == composer ]]; then
      export COMPOSER_CHANNEL=stable
    else
      export COMPOSER_CHANNEL=lts
    fi
    ;;
  postgresql18|postgresql19)
    child=database; apt_names=(python3 gnupg)
    child_args=(install postgresql "${target#postgresql}")
    ;;
  mariadb118|mariadb123)
    child=database; apt_names=(python3 gnupg)
    if [[ "$target" == mariadb118 ]]; then child_args=(install mariadb 11.8)
    else child_args=(install mariadb 12.3); fi
    ;;
  nginx|mysql|postgresql|redis|git|certbot)
    child=system; child_args=("$target")
    ;;
  *) echo "Unsupported install target: $target" >&2; exit 2 ;;
esac
[[ -z "$local_dir" || "$child" != system ]] || {
  echo "This target is installed by Ubuntu APT and has no mirror bundle." >&2; exit 2;
}
[[ "$EUID" -eq 0 ]] || { echo 'Run the bootstrap with sudo (or as root).' >&2; exit 2; }
[[ -r /etc/os-release ]] || { echo "Missing /etc/os-release" >&2; exit 2; }
. /etc/os-release
[[ "${ID:-}" == ubuntu ]] || { echo 'Only Ubuntu is supported.' >&2; exit 2; }
if [[ "$child" == system || "$child" == database ]]; then
  [[ "${VERSION_ID:-}" =~ ^(22\.04|24\.04|26\.04)$ ]] || {
    echo 'Ubuntu 22.04, 24.04 or 26.04 is required for APT targets.' >&2; exit 2;
  }
else
  [[ "${VERSION_CODENAME:-}" == noble ]] || { echo 'This target requires Ubuntu 24.04 (noble).' >&2; exit 2; }
  if [[ "$child" != composer ]]; then
    [[ "$(dpkg --print-architecture)" == amd64 ]] || {
      echo 'PHP source and Docker installers in this mirror currently require amd64.' >&2; exit 2;
    }
  fi
fi
command -v apt-get >/dev/null
command -v dpkg-query >/dev/null
if [[ -z "$local_dir" ]]; then apt_names+=(curl ca-certificates); fi
if [[ "$child" != system ]]; then apt_names+=(coreutils util-linux); fi
if [[ "$child" == composer && -z "${COMPOSER_PHP_BIN:-}" ]] && ! command -v php >/dev/null; then
  php_found=0
  for minor in 8.5 8.4 8.3; do
    if [[ -x "/opt/iran-vps/php/$minor/current/bin/php" ]]; then php_found=1; break; fi
  done
  if (( ! php_found )); then
    echo '[1/3] No PHP CLI found; using Ubuntu PHP CLI for Composer (no FPM change).'
    apt_names+=(php-cli php-mbstring php-xml unzip)
  fi
fi

ensure_apt_packages() {
  local name state
  local missing=()
  for name in "$@"; do
    state="$(dpkg-query -W -f='${db:Status-Status}' "$name" 2>/dev/null || true)"
    [[ "$state" == installed ]] || missing+=("$name")
  done
  (( ${#missing[@]} )) || return 0
  echo "[1/3] Installing missing prerequisites via configured Ubuntu APT: ${missing[*]}"
  local opts=(-o Acquire::Retries=3 -o Acquire::http::Timeout=25
    -o Acquire::https::Timeout=25 -o DPkg::Lock::Timeout=60)
  if ! apt-get "${opts[@]}" update --error-on=any ||
     ! apt-get "${opts[@]}" --no-remove install --no-install-recommends -y "${missing[@]}"; then
    echo "Ubuntu APT prerequisites failed. Check DNS, clock, signed repository configuration and disk space: $docs/installation.md" >&2
    return 1
  fi
}
ensure_apt_packages "${apt_names[@]}"

# This list is generated from scripts/install. CI refuses inconsistent pins.
installer_file="$child.sh"
runner=bash
if [[ "$child" == database ]]; then installer_file=database.py; runner=python3; fi
declare -A installer_sha=(
# BEGIN INSTALLER HASHES
  [docker]=4d2947f1f83e83bf192be7ff08196023956af040ae92accc36e4a5e0caec341e
  [php]=fd379df0ab26f4530bca14264dcd064663f716bf9b90fac6c0b655dee1d8d266
  [composer]=2454ea9f40eb7c67b5fbb45aaca042f006caf90592c9a2ed9fd58fd200bfe6ec
  [system]=4bd5d929b7bd8dc578f66a89491fc3b5133ddb3b706aa74d62c3844eeed991da
  [database]=712e048b3473de09a5c35e481d6a82182f152cc1d1ec8ff2b893a82e87481e6b
# END INSTALLER HASHES
)
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
[[ -z "$local_dir" ]] || child_args+=(--from-dir "$local_dir")
echo '[2/3] Checking the installer checksum.'
if [[ -n "$local_dir" ]]; then
  # The local bundle contains package assets. Installer bytes come from the
  # reviewed checkout copied with this bootstrap, not the bundle directory.
  sibling="$(cd -- "$(dirname -- "$0")" && pwd -P)/install/$installer_file"
  [[ -f "$sibling" && ! -L "$sibling" ]] || {
    echo "Copy the complete reviewed scripts/ directory, including install/$installer_file, to use local mode." >&2; exit 1;
  }
  cp -- "$sibling" "$work/installer"
else
  if ! curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL \
      --retry 3 --connect-timeout 12 --max-time 60 --max-redirs 5 \
      "https://raw.githubusercontent.com/$root_repo/main/scripts/install/$installer_file" \
      -o "$work/installer"; then
    echo "GitHub raw download failed. For Docker/PHP/Composer, use the reviewed scripts and a local bundle: $docs/offline.md" >&2
    exit 1
  fi
fi
if ! ( cd "$work"; printf '%s  installer\n' "${installer_sha[$child]}" | sha256sum --strict -c - ); then
  echo 'Installer checksum mismatch: nothing was executed. Re-copy the matching command from the current README.' >&2
  exit 1
fi
echo "[3/3] Installing $target."
if "$runner" "$work/installer" "${child_args[@]}"; then
  echo "Installation completed: $target"
else
  result=$?
  if [[ "$child" == system ]]; then
    echo "Installation failed (exit $result). Review the APT output above: $docs/installation.md" >&2
  else
    echo "Installation failed (exit $result). Review the previous error. If GitHub API/CDN is blocked, use --from-dir: $docs/offline.md" >&2
  fi
  exit "$result"
fi
