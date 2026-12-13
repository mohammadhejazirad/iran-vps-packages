#!/usr/bin/env bash
# Read-only diagnostics: the optional sample is discarded after measurement.
set -Eeuo pipefail
repo='mohammadhejazirad/iran-vps-packages'
asset=""
if (( $# != 0 )); then
  [[ $# == 2 && "$1" == --asset ]] || {
    echo 'Usage: doctor.sh [--asset https://github.com/mohammadhejazirad/iran-vps-packages/releases/download/TAG/ASSET]' >&2
    exit 2
  }
  asset="$2"
  [[ "$asset" == "https://github.com/$repo/releases/download/"* ]] || exit 2
  [[ "${asset##*/}" =~ ^[A-Za-z0-9._+-]+$ && "$asset" != *'?'* && "$asset" != *'#'* ]] || exit 2
fi
printf '%s\n' 'Iran VPS Packages - read-only diagnostic'
if [[ -r /etc/os-release ]]; then
  . /etc/os-release
  printf 'OS: %s (%s)\n' "${PRETTY_NAME:-unknown}" "${VERSION_CODENAME:-unknown}"
fi
printf 'Architecture: %s\n' "$(uname -m)"
if command -v df >/dev/null; then df -h / | tail -n1; fi
if command -v free >/dev/null; then free -m; fi
for command_name in curl apt-get dpkg jq sha256sum gpg flock systemctl; do
  if command -v "$command_name" >/dev/null; then
    printf '[OK] %s\n' "$command_name"
  else
    printf '[MISSING] %s\n' "$command_name"
  fi
done
failed=0
probe() {
  local label="$1" url="$2" max_time="$3" cap="$4" status
  if status="$(curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL \
      --max-redirs 6 --max-filesize "$cap" --connect-timeout 8 --max-time "$max_time" \
      -o /dev/null -w 'HTTP=%{http_code} bytes=%{size_download} time=%{time_total}s' "$url")"; then
    printf '[OK] %s %s\n' "$label" "$status"
  else
    printf '[FAIL] %s %s\n' "$label" "$status"
    failed=1
  fi
}
if command -v curl >/dev/null; then
  probe 'Release API' "https://api.github.com/repos/$repo/releases?per_page=1" 15 1048576
  probe 'Raw script' "https://raw.githubusercontent.com/$repo/main/scripts/doctor.sh" 15 1048576
  if [[ -n "$asset" ]]; then
    probe 'GitHub Release asset (full transfer, up to 100 MiB)' "$asset" 300 104857600
    echo 'Transport diagnostic only; verify the downloaded artifacts independently before use.'
  else
    echo 'Release CDN was not tested. Pass --asset with an actual release asset URL (try manifest.json first).'
  fi
else
  failed=1
fi
if command -v apt-cache >/dev/null; then
  echo 'Local APT candidate (cached metadata only; does not prove repository reachability):'
  LC_ALL=C apt-cache policy ca-certificates | sed -n '1,4p'
fi
exit "$failed"
