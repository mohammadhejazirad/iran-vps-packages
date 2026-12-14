#!/usr/bin/env bash
# Install or upgrade an explicit allowlist from the host's configured APT sources.
# Does NOT add third-party repositories, remove packages, or perform dist-upgrade.
set -Eeuo pipefail
umask 022

fail() { printf 'IVPS APT: %s\n' "$*" >&2; exit 1; }
usage() {
  printf 'Usage: sudo bash system.sh {nginx|mysql|mariadb|postgresql|redis|git|certbot|nodejs|golang|rust} [install|update]\n' >&2
  exit 2
}
[[ "$#" -ge 1 && "$#" -le 2 ]] || usage
name="$1"
action="${2:-install}"
[[ "$action" == install || "$action" == update ]] || usage
[[ "$EUID" == 0 ]] || fail 'Run as root/sudo'
[[ -r /etc/os-release ]] || fail 'Missing /etc/os-release'
. /etc/os-release
[[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" =~ ^(22\.04|24\.04|26\.04)$ ]] ||
  fail 'Supported hosts: Ubuntu LTS 22.04, 24.04, 26.04 only'
for command_name in apt-get apt-cache dpkg dpkg-query flock; do
  command -v "$command_name" >/dev/null || fail "Missing command: $command_name"
done

case "$name" in
  nginx)      pkgs=(nginx); check=(nginx -v) ;;
  mysql)      pkgs=(mysql-server); check=(mysql --version) ;;
  mariadb)    pkgs=(mariadb-server); check=(mariadb --version) ;;
  postgresql) pkgs=(postgresql); check=(psql --version) ;;
  redis)      pkgs=(redis-server); check=(redis-server --version) ;;
  git)        pkgs=(git); check=(git --version) ;;
  certbot)    pkgs=(certbot python3-certbot-nginx); check=(certbot --version) ;;
  nodejs)     pkgs=(nodejs npm); check=(node --version) ;;
  golang|go)  pkgs=(golang-go); check=(go version) ;;
  rust)       pkgs=(rustc cargo); check=(rustc --version) ;;
  mongodb)
    fail 'MongoDB is not in the default Ubuntu repositories. No verified IVPS mirror installer is published yet; refusing an untrusted source.'
    ;;
  *) usage ;;
esac

exec 9>/var/lock/ivps-apt-install.lock
flock -n 9 || fail 'Another IVPS APT operation is running'
if [[ "$action" == update ]]; then
  for pkg in "${pkgs[@]}"; do
    status="$(dpkg-query -W -f='${db:Status-Abbrev}' "$pkg" 2>/dev/null || true)"
    [[ "$status" == ii* ]] ||
      fail "$pkg is not installed. Use 'ivps install $name' first."
  done
  case "$name" in
    mysql|mariadb|postgresql|redis)
      [[ "${IVPS_ALLOW_SERVICE_RESTART:-}" == yes ]] ||
        fail 'Updating a database can restart its service. Take a verified backup and pass --allow-service-restart to ivps update.'
      ;;
  esac
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
# Abort even if the configured package source is pinned to an older version.
for pkg in "${pkgs[@]}"; do
  old="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null || true)"
  candidate="$(apt-cache policy "$pkg" | awk '/^[[:space:]]*Candidate:/ {print $2;exit}')"
  [[ -n "$candidate" && "$candidate" != '(none)' ]] ||
    fail "No installable candidate for $pkg in configured APT repositories"
  if [[ -n "$old" ]] && dpkg --compare-versions "$candidate" lt "$old"; then
    fail "Downgrade blocked for $pkg ($old -> $candidate)"
  fi
done

plan="$(mktemp)"
trap 'rm -f -- "$plan"' EXIT
if [[ "$action" == update ]]; then
  apt-get -s install --only-upgrade --no-install-recommends -y "${pkgs[@]}" > "$plan"
else
  apt-get -s install --no-install-recommends -y "${pkgs[@]}" > "$plan"
fi
if grep -q '^Remv ' "$plan"; then
  cat "$plan" >&2
  fail 'APT simulation would remove installed packages; operation refused'
fi
if [[ "$action" == update ]]; then
  apt-get install --only-upgrade --no-install-recommends -y "${pkgs[@]}"
else
  apt-get install --no-install-recommends -y "${pkgs[@]}"
fi
"${check[@]}"
printf 'IVPS %s %s completed via configured, signed APT repositories.\n' "$action" "$name"
printf 'APT sources may differ from Ubuntu defaults; review them using apt-cache policy.\n'
printf 'No firewall rules or application/database accounts were modified by IVPS.\n'
