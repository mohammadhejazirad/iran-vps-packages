#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
for path in README.md SECURITY.md LICENSE .github/workflows/validate.yml \
  .github/workflows/sync-docker.yml .github/workflows/sync-php.yml \
  scripts/install/docker.sh scripts/install/php.sh scripts/install/system.sh \
  scripts/sync/docker.sh scripts/sync/php.sh scripts/sync/composer.sh \
  scripts/install/composer.sh .github/workflows/sync-composer.yml \
  scripts/ivps.sh scripts/menu.sh scripts/install/database.py \
  scripts/install/php-extension.sh scripts/sync/pecl.py \
  scripts/install/runtime.py scripts/sync/runtime.py \
  scripts/install/vendor-apt.py tests/test_runtime.py \
  .github/workflows/sync-runtimes.yml .github/workflows/test-runtimes.yml \
  .github/workflows/test-vendor-apt.yml docs/fa/production.md \
  data/php-extensions.json .github/workflows/sync-pecl-extensions.yml \
  .github/workflows/test-pecl-source.yml docs/fa/php-extensions.md \
  scripts/smoke-database.sh data/versions.json \
  .github/workflows/test-database-mirrors.yml .github/workflows/sync-databases.yml \
  docs/fa/installation.md docs/en/installation.md; do
  test -s "$path" || { echo "Missing file: $path" >&2; exit 1; }
done
while IFS= read -r -d '' file; do
  bash -n "$file"
  head -n1 "$file" | grep -qx '#!/usr/bin/env bash' || { echo "Not Bash: $file" >&2; exit 1; }
done < <(find scripts tests -type f -name '*.sh' -print0)
! grep -R -nE 'trusted=yes|allow-unauthenticated|--insecure|--no-check-certificate' scripts/ 
echo 'Shell syntax, layout and security keyword checks: OK'
