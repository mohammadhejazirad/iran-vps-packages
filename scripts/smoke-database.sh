#!/usr/bin/env bash
# Inside a single-use Ubuntu test container only; never run on a live VPS.
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive
[[ -f /.dockerenv && -d /bundle && -d /project ]] || { echo 'Disposable container required' >&2; exit 2; }
[[ "${FAMILY:-}" == postgresql || "${FAMILY:-}" == mariadb ]] || exit 2
[[ "${MAJOR:-}" =~ ^[0-9]+([.][0-9]+)?$ ]] || exit 2
apt-get -o Acquire::Retries=3 update --error-on=any
apt-get --no-remove install -y --no-install-recommends python3 gnupg ca-certificates
python3 /project/scripts/install/database.py install "$FAMILY" "$MAJOR" --from-dir /bundle
if [[ "$FAMILY" == postgresql ]]; then
  pg_isready -q || pg_ctlcluster "$MAJOR" main start
  pg_isready
  version="$(runuser -u postgres -- psql -Atc 'SHOW server_version_num')"
  (( version / 10000 == MAJOR ))
  [[ "$(runuser -u postgres -- psql -Atc 'SHOW listen_addresses')" == localhost ]]
else
  service mariadb start
  version="$(mariadb --batch --skip-column-names -e 'SELECT VERSION()')"
  [[ "$version" == "$MAJOR".* ]]
  bind="$(mariadb --batch --skip-column-names -e 'SELECT @@bind_address')"
  [[ "$bind" == 127.0.0.1 || "$bind" == ::1 || "$bind" == localhost ]]
fi

# Repeatable same-branch patch update: does not perform a major migration.
python3 /project/scripts/install/database.py update "$FAMILY" "$MAJOR" \
  --from-dir /bundle --backup-confirmed --allow-service-restart
if [[ "$FAMILY" == postgresql ]]; then
  pg_isready -q || pg_ctlcluster "$MAJOR" main start
  version="$(runuser -u postgres -- psql -Atc 'SHOW server_version_num')"
  (( version / 10000 == MAJOR ))
else
  service mariadb status || service mariadb start
  version="$(mariadb --batch --skip-column-names -e 'SELECT VERSION()')"
  [[ "$version" == "$MAJOR".* ]]
fi
echo "Database install + patch-update smoke successful: $FAMILY $MAJOR"
