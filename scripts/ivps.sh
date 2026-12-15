#!/usr/bin/env bash
# IVPS lifecycle dispatcher. The individual installers verify provenance.
set -Eeuo pipefail
umask 022
REPO=mohammadhejazirad/iran-vps-packages
BASE=/opt/iran-vps/manager
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
FILES=(scripts/ivps.sh scripts/menu.sh scripts/php-global.sh scripts/doctor.sh scripts/install/php.sh scripts/install/php-extension.sh scripts/install/runtime.py scripts/install/vendor-apt.py scripts/install/docker.sh scripts/install/composer.sh scripts/install/system.sh scripts/install/database.py data/versions.json data/php-extensions.json)
die(){ echo "ivps: $*" >&2; exit 1; }
usage(){
cat <<'HELP'
ivps [menu] | self-update | list | versions [PRODUCT] | version | doctor | status [php]
ivps install php 8.4 [--global] | update php 8.4 [--global]
ivps php use 8.5 | php unset | php extensions 8.4
ivps install nodejs 26 [--global] | update nodejs [26] [--global]
ivps install golang 1.27 [--global] | update golang [1.27] [--global]
ivps install mongodb 9.0 | update mongodb 9.0 --backup-confirmed --allow-service-restart
ivps install mysql 8.4 | install nginx stable|mainline | install redis official
ivps php ext catalog | php ext list 8.4
sudo ivps php ext install redis 8.4 [--restart-fpm]
sudo ivps php ext update mongodb 8.5 [--restart-fpm]
sudo ivps php ext disable redis 8.4 | php ext enable redis 8.4
ivps install docker | update docker --allow-service-restart
ivps install composer [stable|lts] | update composer [stable|lts]
ivps install|update postgresql {14|16|18|19} | mariadb {11.8|12.3}
ivps install|update nginx|mysql|mariadb|postgresql|redis|nodejs|golang|rust|git|certbot
Versioned DB updates require --allow-service-restart and --backup-confirmed.
PostgreSQL 14 is EOL: install requires --allow-eol.
MongoDB/MySQL/Redis/Nginx vendor channels require HTTPS access to signed upstream APT repositories.
PHP/Docker/Composer require Ubuntu 24.04 amd64. Node.js/Go/vendor APT: Ubuntu 22.04/24.04/26.04 amd64.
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
nginx        distro / official signed APT   Ubuntu distro or official stable/mainline (online)
mysql        distro / official signed APT   Ubuntu distro or MySQL 8.4 LTS (online)
mariadb      Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
postgresql   Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
redis        distro / official signed APT   Ubuntu distro or Redis official (online)
nodejs       official GPG-verified mirror      Node 22/24/26 LTS, signed snapshots with same-major patch updates
golang       go.dev SHA256 verified mirror    Go 1.26/1.27, same-branch patch updates
rust         Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
git          Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
certbot      Ubuntu configured APT            available: 22.04/24.04/26.04 (distro versions)
mongodb      official signed vendor APT      MongoDB 9.0/8.0 (online; OS support enforced)
PACKAGES
}
self_update(){
  root_required
  for cmd in curl jq flock sha256sum mktemp python3; do command -v "$cmd" >/dev/null || die "Missing $cmd"; done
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
      case "$relative" in
        *.sh) bash -n "$stage/$relative" ;;
        *.py) python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$stage/$relative" ;;
        *.json) jq -e '.schema == 1' "$stage/$relative" >/dev/null ;;
      esac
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
  local action="${1:-menu}" name minor flag channel
  [[ "$#" == 0 ]] || shift
  case "$action" in
    help|-h|--help) usage ;;
    menu)
      [[ "$#" == 0 ]] || die 'Usage: ivps menu'
      bash "$(file menu.sh)" ;;
    versions)
      [[ "$#" -le 1 ]] || die 'Usage: ivps versions [PRODUCT]'
      local catalog="$ROOT/../data/versions.json"
      [[ -f "$catalog" ]] || die 'Versions catalog missing; run sudo ivps self-update'
      if [[ "$#" == 1 ]]; then
        jq -er --arg product "$1" '.packages[$product] // empty |
          "Product: " + $product + "\nBranches: " + (.channels|join(", ")) +
          "\nDefault: " + .default + "\nMirror status: " + .mirror_status +
          (if .notes then "\nNotes: " + .notes else "" end)' "$catalog" ||
          die 'Unknown product'
      else
        jq -r '.packages | to_entries | sort_by(.key)[] |
          "\(.key): \(.value.channels|join(", ")) [\(.value.mirror_status)]"' "$catalog"
      fi ;;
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
      elif [[ "$name" == nodejs || "$name" == golang ]]; then
        local branch
        for branch in $( [[ "$name" == nodejs ]] && echo '22 24 26' || echo '1.26 1.27'); do
          local executable="/opt/iran-vps/runtime/$name/$branch/current/bin"
          if [[ -x "$executable/$( [[ "$name" == nodejs ]] && echo node || echo go )" ]]; then
            python3 "$(file install/runtime.py)" status "$name" "$branch"
          else
            echo "$name $branch: not installed"
          fi
        done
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
        ext|extension)
          [[ "$#" -gt 0 ]] || die 'Usage: ivps php ext {catalog|list|install|update|enable|disable}'
          bash "$(file install/php-extension.sh)" "$@" ;;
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
        php-ext|php-extension)
          [[ "$#" -ge 2 ]] || die 'Usage: ivps install|update php-ext NAME PHP_MINOR [OPTIONS]'
          bash "$(file install/php-extension.sh)" "$action" "$@" ;;
        php)
          if [[ "$#" == 0 && "$action" == update ]]; then
            local installed_minors=() found_minor
            for found_minor in 8.3 8.4 8.5; do
              [[ ! -x "/opt/iran-vps/php/$found_minor/current/bin/php" ]] ||
                installed_minors+=("$found_minor")
            done
            [[ "${#installed_minors[@]}" == 1 ]] ||
              die 'PHP update without VERSION requires exactly one installed PHP minor'
            set -- "${installed_minors[0]}"
          fi
          [[ "$#" -ge 1 ]] || die 'Specify PHP minor: 8.3|8.4|8.5'
          minor="$1"; shift
          minor_ok "$minor" || die 'Unsupported PHP version'
          if [[ "$action" == update && ! -x "/opt/iran-vps/php/$minor/current/bin/php" ]]; then
            die "PHP $minor is not installed; use install first"
          fi
          flag=''
          if [[ "$#" -gt 0 ]]; then
            [[ "$#" == 1 && "$1" == --global ]] || die 'Unexpected PHP option'
            flag=yes
          fi
          PHP_MINOR="$minor" bash "$(file install/php.sh)"
          if [[ "$flag" == yes ]]; then bash "$(file php-global.sh)" use "$minor"; fi ;;
        nodejs|golang|go)
          [[ "$name" != go ]] || name=golang
          local runtime_args=("$action" "$name")
          local runtime_major=''
          if [[ "$#" -gt 0 && "$1" != --global ]]; then
            runtime_major="$1"; shift
          fi
          case "$name:$runtime_major" in
            nodejs:|nodejs:22|nodejs:24|nodejs:26|golang:|golang:1.26|golang:1.27) ;;
            *) die 'Invalid runtime branch: Node.js 22/24/26, Go 1.26/1.27' ;;
          esac
          if [[ -z "$runtime_major" && "$action" == install ]]; then
            die "Specify a branch for installation (e.g. ivps install $name 26)"
          fi
          if [[ -n "$runtime_major" ]]; then runtime_args+=("$runtime_major"); fi
          if [[ "$#" -gt 0 ]]; then
            [[ "$#" == 1 && "$1" == --global ]] || die 'Unexpected runtime option'
            runtime_args+=(--global)
          fi
          python3 "$(file install/runtime.py)" "${runtime_args[@]}" ;;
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
        postgresql|mariadb)
          if [[ "$#" -eq 1 && "$1" == --allow-service-restart ]]; then
            IVPS_ALLOW_SERVICE_RESTART=yes bash "$(file install/system.sh)" "$name" "$action"
          elif [[ "$#" -gt 0 ]]; then
            local selected="$1"
            shift
            case "$name:$selected" in
              postgresql:14|postgresql:16|postgresql:18|postgresql:19|mariadb:11.8|mariadb:12.3) ;;
              *) die 'Invalid database branch. Run: ivps versions' ;;
            esac
            local allow_eol=no restart=no backup=no
            while [[ "$#" -gt 0 ]]; do
              case "$1" in
                --allow-eol) allow_eol=yes ;;
                --allow-service-restart) restart=yes ;;
                --backup-confirmed) backup=yes ;;
                *) die "Invalid database option: $1" ;;
              esac
              shift
            done
            [[ "$selected" != 14 || "$name" != postgresql || "$allow_eol" == yes ]] ||
              die 'PostgreSQL 14 reached EOL in 2026-11; add --allow-eol only for legacy deployments'
            [[ "$action" != update || ( "$restart" == yes && "$backup" == yes ) ]] ||
              die 'Database patch update requires --allow-service-restart --backup-confirmed (verified backup required)'
            command -v python3 >/dev/null || die 'Python3 is required to verify vendor-signed database bundles'
            if [[ "$action" == update ]]; then
              python3 "$(file install/database.py)" update "$name" "$selected" --backup-confirmed --allow-service-restart
            else
              python3 "$(file install/database.py)" install "$name" "$selected"
            fi
          else
            IVPS_ALLOW_SERVICE_RESTART='' bash "$(file install/system.sh)" "$name" "$action"
          fi ;;
        nginx)
          if [[ "$#" -gt 0 && ( "$1" == stable || "$1" == mainline ) ]]; then
            channel="$1"; shift
            local argv=("$action" nginx "$channel")
            if [[ "$action" == update ]]; then
              [[ "$#" == 1 && "$1" == --allow-service-restart ]] ||
                die 'Nginx vendor update requires --allow-service-restart'
              argv+=(--allow-service-restart)
            else
              [[ "$#" == 0 ]] || die 'Unexpected nginx options'
            fi
            python3 "$(file install/vendor-apt.py)" "${argv[@]}"
          else
            [[ "$#" == 0 || ( "$#" == 1 && "$1" == distro ) ]] ||
              die 'Nginx channel must be distro/stable/mainline'
            IVPS_ALLOW_SERVICE_RESTART='' bash "$(file install/system.sh)" "$name" "$action"
          fi ;;
        mysql|mongodb|redis)
          channel=''
          if [[ "$#" -gt 0 && "$1" != --allow-service-restart && "$1" != --backup-confirmed ]]; then
            channel="$1"; shift
          fi
          if [[ "$name" == mongodb && -z "$channel" ]]; then channel=9.0; fi
          if [[ "$name" == mysql && -z "$channel" || "$name" == redis && -z "$channel" ]]; then
            if [[ "$#" -gt 0 ]]; then
              [[ "$#" == 1 && "$1" == --allow-service-restart ]] ||
                die 'Unexpected distro database option'
              flag=yes
            else flag=''; fi
            IVPS_ALLOW_SERVICE_RESTART="$flag" bash "$(file install/system.sh)" "$name" "$action"
          else
            case "$name:$channel" in
              mongodb:9.0|mongodb:8.0|mysql:8.4|redis:official) ;;
              *) die 'Unsupported official vendor channel. See ivps versions' ;;
            esac
            local argv=("$action" "$name" "$channel")
            if [[ "$action" == update ]]; then
              [[ "$#" == 2 && "$1" == --allow-service-restart && "$2" == --backup-confirmed ]] ||
                die 'Vendor database update requires --allow-service-restart --backup-confirmed'
              argv+=(--allow-service-restart --backup-confirmed)
            else
              [[ "$#" == 0 ]] || die 'Unexpected database installation options'
            fi
            python3 "$(file install/vendor-apt.py)" "${argv[@]}"
          fi ;;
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
