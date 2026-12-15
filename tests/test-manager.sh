#!/usr/bin/env bash
# Read-only and rootless smoke tests for the IVPS command dispatcher.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
for file in scripts/ivps.sh scripts/php-global.sh scripts/install/php.sh scripts/install/docker.sh scripts/install/composer.sh scripts/install/system.sh; do
  bash -n "$file"
done
bash scripts/ivps.sh help | grep -F 'self-update' >/dev/null
bash scripts/ivps.sh versions | grep -F 'postgresql' >/dev/null
bash scripts/ivps.sh versions postgresql | grep -F '19' >/dev/null
bash scripts/ivps.sh php ext catalog | grep -F 'mongodb' >/dev/null
bash scripts/ivps.sh php ext catalog | grep -F 'redis' >/dev/null
bash scripts/ivps.sh php ext help | grep -F 'php ext install' >/dev/null
if bash scripts/ivps.sh php ext catalog extra >/dev/null 2>&1; then
  echo 'Unexpected extension catalog argument was accepted' >&2
  exit 1
fi
bash scripts/ivps.sh versions mariadb | grep -F '12.3' >/dev/null
bash scripts/ivps.sh versions nginx | grep -F 'stable' >/dev/null
bash scripts/ivps.sh versions nodejs | grep -F '26' >/dev/null
bash scripts/ivps.sh versions golang | grep -F '1.27' >/dev/null
bash scripts/ivps.sh list | grep -Fi 'nodejs' >/dev/null
# Confirm a zero-argument invocation genuinely presents the interactive menu.
if command -v script >/dev/null; then
  output="$(printf '0\n' | script -qfec 'bash scripts/ivps.sh' /dev/null)"
  [[ "$output" == *"IVPS Manager"* ]] || {
    echo 'Interactive menu did not render inside a pseudo-terminal' >&2
    exit 1
  }
fi
bash scripts/ivps.sh versions mongodb | grep -F 'official-vendor-apt-online' >/dev/null
# Running IVPS with no arguments in a non-TTY environment must fail immediately.
if ! test -t 0; then
  if bash scripts/ivps.sh </dev/null >/dev/null 2>&1; then
    echo 'Non-TTY menu must not start successfully' >&2
    exit 1
  fi
fi
python3 -m py_compile scripts/install/database.py

bash scripts/ivps.sh list | grep -Fi 'mongodb' >/dev/null
bash scripts/ivps.sh version | grep -F 'IVPS' >/dev/null
bash scripts/ivps.sh status php | grep -F 'PHP 8.4' >/dev/null
bash scripts/php-global.sh status | grep -F 'global PHP' >/dev/null
# These must fail before invoking any network or apt operation.
if bash scripts/ivps.sh php extensions 8.9 >/dev/null 2>&1; then
  echo 'Unsupported PHP branch was accepted' >&2; exit 1
fi
if bash scripts/ivps.sh install php 8.2 >/dev/null 2>&1; then
  echo 'Unsupported PHP version was accepted' >&2; exit 1
fi
if bash scripts/ivps.sh install mongodb >/dev/null 2>&1; then
  echo 'Unavailable MongoDB mirror was accepted' >&2; exit 1
fi
if bash scripts/ivps.sh install made-up-package >/dev/null 2>&1; then
  echo 'Unknown product was accepted' >&2; exit 1
fi
echo 'IVPS CLI smoke tests passed'

# PostgreSQL 14 is intentionally legacy-only; never allow silent unsupported major upgrades.
if bash scripts/ivps.sh install postgresql 14 >/dev/null 2>&1; then
  echo 'PostgreSQL 14 without EOL acknowledgement was accepted' >&2
  exit 1
fi
if bash scripts/ivps.sh update postgresql 18 >/dev/null 2>&1; then
  echo 'Database update without backup/restart confirmation was accepted' >&2
  exit 1
fi
