#!/usr/bin/env bash
# Read-only environment and connectivity diagnostic; does not modify the VPS.
set -Eeuo pipefail
printf '%s\n' 'Iran VPS Packages - read-only diagnostic'
if [[ -r /etc/os-release ]]; then
  . /etc/os-release
  printf 'OS: %s (%s)\n' "${PRETTY_NAME:-unknown}" "${VERSION_CODENAME:-unknown}"
fi
printf 'Architecture: %s\n' "$(uname -m)"
if command -v df >/dev/null; then df -h / | tail -n1; fi
for command_name in curl apt-get dpkg jq sha256sum gpg flock; do
  if command -v "$command_name" >/dev/null; then
    printf '[OK] %s\n' "$command_name"
  else
    printf '[MISSING] %s\n' "$command_name"
  fi
done
if command -v curl >/dev/null; then
  for url in \
    'https://api.github.com' \
    'https://raw.githubusercontent.com' \
    'https://github.com/mohammadhejazirad/iran-vps-packages/releases'; do
    status="$(curl --proto '=https' --tlsv1.2 -sSL -o /dev/null -w '%{http_code}' \
      --connect-timeout 8 --max-time 15 "$url" || true)"
    printf '[HTTP %s] %s\n' "${status:-000}" "$url"
  done
fi
cat <<'NOTE'
Release assets may redirect to other CDN hosts. A successful response above
DOES NOT prove the .deb payload can be downloaded end-to-end from this VPS.
NOTE
