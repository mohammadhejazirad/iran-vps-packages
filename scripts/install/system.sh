#!/usr/bin/env bash
# Install packages supplied by the Ubuntu distribution, never from an untrusted external PPA.
set -Eeuo pipefail
usage() {
  printf 'Usage: sudo bash system.sh {nginx|mysql|postgresql|redis|git|certbot}\n' >&2
  exit 2
}
[[ "${EUID}" -eq 0 ]] || { echo 'Please run with sudo/root.' >&2; exit 2; }
[[ "$#" -eq 1 ]] || usage
[[ -r /etc/os-release ]] || { echo 'Missing /etc/os-release' >&2; exit 2; }
. /etc/os-release
[[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" =~ ^(22\.04|24\.04|26\.04)$ ]] || {
  echo 'Only Ubuntu LTS 22.04, 24.04 and 26.04 are supported.' >&2; exit 2;
}
command -v apt-get >/dev/null || exit 2
case "$1" in
  nginx)          pkgs=(nginx); check=(nginx -v) ;;
  mysql)          pkgs=(mysql-server); check=(mysql --version) ;;
  postgresql)     pkgs=(postgresql); check=(psql --version) ;;
  redis)          pkgs=(redis-server); check=(redis-server --version) ;;
  git)            pkgs=(git); check=(git --version) ;;
  certbot)        pkgs=(certbot python3-certbot-nginx); check=(certbot --version) ;;
  *) usage ;;
esac
# No repository change, firewall change, anonymous access, or service exposure.
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install --no-install-recommends -y "${pkgs[@]}"
"${check[@]}"
echo 'Installed from signed Ubuntu APT sources. Review service configuration before exposing ports.'
