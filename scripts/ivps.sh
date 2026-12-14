#!/usr/bin/env bash
# IVPS lifecycle dispatcher. The individual installers verify provenance.
set -Eeuo pipefail
umask 022
REPO=mohammadhejazirad/iran-vps-packages
BASE=/opt/iran-vps/manager
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
FILES=(scripts/ivps.sh scripts/php-global.sh scripts/doctor.sh scripts/install/php.sh scripts/install/docker.sh scripts/install/composer.sh scripts/install/system.sh)
die(){ echo "ivps: $*" >&2; exit 1; }
usage(){
cat <<'HELP'
ivps self-update | list | version | doctor | status [php]
ivps install php 8.4 [--global] | update php 8.4 [--global]
ivps php use 8.5 | php unset | php extensions 8.4
ivps install docker | update docker --allow-service-restart
ivps install composer [stable|lts] | update composer [stable|lts]
ivps install|update nginx|mysql|mariadb|postgresql|redis|nodejs|golang|rust|git|certbot
Database updates require --allow-service-restart. MongoDB: unsupported mirror.
PHP/Docker/Composer require Ubuntu 24.04 amd64. Other products use Ubuntu APT.
HELP
}
root_required(){ [[ "$EUID" == 0 ]] || die 'Run with sudo'; }
file(){ [[ -f "$ROOT/$1" ]] || die "Missing CLI script $1. Run self-update."; echo "$ROOT/$1"; }
minor_ok(){ [[ "$1" =~ ^8\.(3|4|5)$ ]]; }
system_ok(){ case "$1" in nginx|mysql|mariadb|postgresql|redis|nodejs|golang|rust|git|certbot) return 0;; *) return 1;; esac; }
db_ok(){ case "$1" in mysql|mariadb|postgresql|redis) return 0;; *) return 1;; esac; }
list_packages(){
cat <<'PACKAGES'
PRODUCT      SOURCE                           STATUS
php          signed PHP.net GitHub Release    beta; Ubuntu 24.04 amd64
docker       signed vendor GitHub Release     beta; Ubuntu 24.04 amd64
composer     original PHAR GitHub Release     beta; Ubuntu 24.04 amd64
nginx        Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
mysql        Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
mariadb      Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
postgresql   Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
redis        Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
nodejs       Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
golang       Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
rust         Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
git          Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
certbot      Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
mongodb      no verified IVPS mirror          unsupported: install intentionally refused
PACKAGES
}
self_update(){
  root_required
  for cmd in curl jq flock sha256sum mktemp; do command -v "$cmd" >/dev/null || die "Missing $cmd"; done
  exec 9>/var/lock/ivps-manager.lock
  flock -n 9 || die 'Manager is busy'
  [[ ! -L "$BASE" && ! -L "$BASE/releases" ]] || die 'Unsafe manager directory'
  install -d -m 0755 "$BASE/releases" /usr/local/bin
  work="$(mktemp -d)"
  stage=''
  temporary=''
  trap 'rm -rf -- "$work"; [[ -z "$stage" ]] || rm -rf -- "$stage"; [[ -z "$temporary" ]] || rm -f -- "$temporary"' EXIT
  headers=(-H 'Accept: application/vnd.github+json')
  if [[ -n "${GH_TOKEN:-}" ]]; then headers+=(-H "Authorization: Bearer $GH_TOKEN"); fi
  curl --proto '=https' --tlsv1.2 -fsS --retry 4 --connect-timeout 20 --max-time 120 \
    "${headers[@]}" "https://api.github.com/repos/$REPO/commits/main" -o "$work/commit.json"
  sha="$(jq -er '.sha' "$work/commit.json")"
  [[ "$sha" =~ ^[a-f0-9]{40}$ ]] || die 'Invalid commit SHA'
  target="$BASE/releases/$sha"
  if [[ ! -e "$target" && ! -L "$target" ]]; then
    stage="$(mktemp -d "$BASE/releases/.stage.XXXXXXXX")"
    for relative in "${FILES[@]}"; do
      install -d -m 0755 "$stage/$(dirname "$relative")"
      curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fLSs \
        --retry 4 --connect-timeout 20 --max-time 180 \
        "https://raw.githubusercontent.com/$REPO/$sha/$relative" -o "$stage/$relative"
      [[ -s "$stage/$relative" ]] || die "Empty script $relative"
      bash -n "$stage/$relative"
      chmod 0755 "$stage/$relative"
    done
    (cd "$stage" && sha256sum "${FILES[@]}" > SHA256SUMS)
    chmod 0644 "$stage/SHA256SUMS"
    chmod 0755 "$stage"
    mv -- "$stage" "$target"
    stage=''
  else
    [[ -d "$target" && ! -L "$target" ]] || die 'Unsafe release directory'
    (cd "$target" && sha256sum -c SHA256SUMS) || die 'Manager release corrupted'
  fi
  launcher=/usr/local/bin/ivps
  if [[ -e "$launcher" || -L "$launcher" ]]; then
    [[ -f "$launcher" && ! -L "$launcher" ]] &&
      grep -Fxq '# managed-by: iran-vps-packages cli' "$launcher" ||
      die "Unmanaged $launcher; refusing overwrite"
  fi
  temporary="$(mktemp /usr/local/bin/.ivps.XXXXXXXX)"
  cat > "$temporary" <<'WRAPPER'
#!/usr/bin/env bash
# managed-by: iran-vps-packages cli
exec /opt/iran-vps/manager/current/scripts/ivps.sh "$@"
WRAPPER
  chmod 0755 "$temporary"
  previous="$(readlink "$BASE/current" 2>/dev/null || true)"
  [[ ! -e "$BASE/current" || -L "$BASE/current" ]] || die 'Unmanaged current directory'
  ln -s "$target" "$BASE/.current.$$"
  mv -Tf "$BASE/.current.$$" "$BASE/current"
  if ! mv -fT "$temporary" "$launcher"; then
    if [[ -n "$previous" ]]; then
      ln -s "$previous" "$BASE/.rollback.$$"
      mv -Tf "$BASE/.rollback.$$" "$BASE/current"
    else
      rm -f "$BASE/current"
    fi
    die 'Manager activation failed'
  fi
  temporary=''
  "$launcher" version
}
main(){
  local action="${1:-help}" name minor flag channel
  [[ "$#" == 0 ]] || shift
  case "$action" in
    help|-h|--help) usage ;;
    list) list_packages ;;
    version) echo "IVPS manager: $(readlink "$BASE/current" 2>/dev/null || echo standalone)" ;;
    doctor) bash "$(file doctor.sh)" "$@" ;;
    self-update|self-install)
      [[ "$#" == 0 ]] || die 'Unexpected arguments'
      self_update ;;
    status)
      name="${1:-php}"
      [[ "$#" -le 1 ]] || die 'Unexpected arguments'
      if [[ "$name" == php || "$name" == all ]]; then
        for minor in 8.3 8.4 8.5; do
          bin="/opt/iran-vps/php/$minor/current/bin/php"
          if [[ -x "$bin" ]]; then "$bin" -r 'echo "PHP ", PHP_VERSION, PHP_EOL;'
          else echo "PHP $minor: not installed"; fi
        done
        bash "$(file php-global.sh)" status
      else
        command -v "$name" || echo "$name not found"
      fi ;;
    php)
      name="${1:-}"; [[ "$#" == 0 ]] || shift
      case "$name" in
        use)
          [[ "$#" == 1 ]] && minor_ok "$1" || die 'Usage: ivps php use VERSION'
          root_required; bash "$(file php-global.sh)" use "$1" ;;
        unset)
          [[ "$#" == 0 ]] || die 'Unexpected arguments'
          root_required; bash "$(file php-global.sh)" unset ;;
        extensions)
          [[ "$#" == 1 ]] && minor_ok "$1" || die 'Usage: ivps php extensions VERSION'
          bin="/opt/iran-vps/php/$1/current/bin/php"
          [[ -x "$bin" ]] || die 'Version not installed'
          "$bin" -m ;;
        *) die 'Usage: ivps php use|unset|extensions' ;;
      esac ;;
    install|update)
      root_required
      [[ "$#" -ge 1 ]] || die 'Specify product'
      name="$1"; shift
      case "$name" in
        php)
          [[ "$#" -ge 1 ]] || die 'Specify PHP minor'
          minor="$1"; shift
          minor_ok "$minor" || die 'Unsupported PHP version'
          flag=''
          if [[ "$#" -gt 0 ]]; then
            [[ "$#" == 1 && "$1" == --global ]] || die 'Unexpected PHP option'
            flag=yes
          fi
          PHP_MINOR="$minor" bash "$(file install/php.sh)"
          if [[ "$flag" == yes ]]; then bash "$(file php-global.sh)" use "$minor"; fi ;;
        docker)
          flag=''
          if [[ "$#" -gt 0 ]]; then
            [[ "$#" == 1 && "$1" == --allow-service-restart ]] || die 'Unexpected Docker option'
            flag=yes
          fi
          [[ "$action" != update || "$flag" == yes ]] ||
            die 'Docker update requires --allow-service-restart'
          bash "$(file install/docker.sh)" ;;
        composer)
          [[ "$#" -le 1 ]] || die 'Unexpected composer option'
          channel="${1:-stable}"
          [[ "$channel" == stable || "$channel" == lts ]] || die 'Invalid composer channel'
          COMPOSER_CHANNEL="$channel" bash "$(file install/composer.sh)" ;;
        mongodb) die 'No verified MongoDB mirror installer available' ;;
        *)
          system_ok "$name" || die "Unknown product $name"
          flag=''
          if [[ "$#" -gt 0 ]]; then
            [[ "$#" == 1 && "$1" == --allow-service-restart ]] || die 'Unexpected option'
            db_ok "$name" || die 'Restart option applies only to databases'
            flag=yes
          fi
          IVPS_ALLOW_SERVICE_RESTART="$flag" bash "$(file install/system.sh)" "$name" "$action" ;;
      esac ;;
    *) die "Unknown command $action" ;;
  esac
}
main "$@"
