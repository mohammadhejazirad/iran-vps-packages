#!/usr/bin/env bash
# Installer via Composer upstream; intentionally refuses unchecked downloads.
set -Eeuo pipefail
[[ "${EUID}" -eq 0 ]] || { echo 'Please run with sudo/root.' >&2; exit 2; }
[[ -r /etc/os-release ]] || exit 2
. /etc/os-release
[[ "${ID:-}" == ubuntu ]] || { echo 'Ubuntu only.' >&2; exit 2; }
for cmd in php curl sha384sum; do command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 2; }; done
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 --connect-timeout 15 --max-time 120 \
  https://composer.github.io/installer.sig -o "$work/expected"
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 --connect-timeout 15 --max-time 120 \
  https://getcomposer.org/installer -o "$work/composer-setup.php"
expected="$(cat "$work/expected")"
[[ "$expected" =~ ^[a-fA-F0-9]{96}$ ]] || { echo 'Invalid upstream signature hash' >&2; exit 1; }
actual="$(sha384sum "$work/composer-setup.php" | awk '{print $1}')"
[[ "$actual" == "$expected" ]] || { echo 'Composer installer hash mismatch' >&2; exit 1; }
php "$work/composer-setup.php" --install-dir=/usr/local/bin --filename=composer
composer --version
