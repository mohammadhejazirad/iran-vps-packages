#!/usr/bin/env bash
# Safe interactive menu for the IVPS CLI. No shell eval or untrusted commands.
set -Eeuo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
if [[ ! -t 0 || ! -t 1 ]]; then
  printf 'IVPS menu requires an interactive TTY. For automation run: ivps help\n' >&2
  exit 2
fi
command -v bash >/dev/null || exit 2
call_ivps() {
  local args=("$@")
  printf '\nCommand: ivps'
  printf ' %q' "${args[@]}"
  printf '\n'
  if [[ "${args[0]:-}" == "install" || "${args[0]:-}" == "update" ||
        "${args[0]:-}" == "self-update" ||
        ( "${args[0]:-}" == "php" && "${args[1]:-}" != "extensions" ) ]]; then
    local confirmed
    read -r -p 'Proceed? [y/N]: ' confirmed || return 0
    [[ "$confirmed" == "y" || "$confirmed" == "Y" ]] || {
      printf 'Canceled.\n'
      return 0
    }
    if [[ "$EUID" == 0 ]]; then
      bash "$HERE/ivps.sh" "${args[@]}"
    else
      sudo -- bash "$HERE/ivps.sh" "${args[@]}"
    fi
  else
    bash "$HERE/ivps.sh" "${args[@]}"
  fi
}
choose_product() {
  printf '\nProducts / نرم‌افزارها:\n' >&2
  printf '  1. PHP        2. Docker       3. Composer\n' >&2
  printf '  4. PostgreSQL 5. MariaDB      6. MySQL\n' >&2
  printf '  7. Redis      8. MongoDB      9. Nginx\n' >&2
  printf ' 10. Node.js   11. Go          12. Rust\n' >&2
  printf ' 13. Git       14. Certbot      0. Back\n' >&2
  local choice
  read -r -p 'Product number: ' choice || return 1
  case "$choice" in
    1) echo php ;; 2) echo docker ;; 3) echo composer ;;
    4) echo postgresql ;; 5) echo mariadb ;; 6) echo mysql ;;
    7) echo redis ;; 8) echo mongodb ;; 9) echo nginx ;;
    10) echo nodejs ;; 11) echo golang ;; 12) echo rust ;;
    13) echo git ;; 14) echo certbot ;; 0) return 1 ;;
    *) printf 'Invalid product selection.\n' >&2; return 1 ;;
  esac
}
choose_version() {
  local product="$1" choice
  case "$product" in
    php)
      printf 'PHP: 1) 8.5  2) 8.4  3) 8.3\n' >&2
      read -r -p 'Version: ' choice || return 1
      case "$choice" in 1) echo 8.5 ;; 2) echo 8.4 ;; 3) echo 8.3 ;; *) return 1 ;; esac ;;
    postgresql)
      printf 'PostgreSQL: 1) 19 (latest)  2) 18  3) 16  4) 14 (EOL, legacy only)\n' >&2
      read -r -p 'Version: ' choice || return 1
      case "$choice" in 1) echo 19 ;; 2) echo 18 ;; 3) echo 16 ;; 4) echo 14 ;; *) return 1 ;; esac ;;
    mariadb)
      printf 'MariaDB LTS: 1) 12.3  2) 11.8\n' >&2
      read -r -p 'Version: ' choice || return 1
      case "$choice" in 1) echo 12.3 ;; 2) echo 11.8 ;; *) return 1 ;; esac ;;
    mysql)
      printf 'MySQL: 1) Ubuntu APT version  2) 8.4 LTS mirror (not published)\n' >&2
      read -r -p 'Version: ' choice || return 1
      case "$choice" in 1) echo distro ;; 2) echo 8.4 ;; *) return 1 ;; esac ;;
    mongodb)
      printf 'MongoDB: 1) 9.0  2) 8.0 (availability depends on Ubuntu)\n' >&2
      read -r -p 'Version: ' choice || return 1
      case "$choice" in 1) echo 9.0 ;; 2) echo 8.0 ;; *) return 1 ;; esac ;;
    nginx)
      printf 'Nginx: 1) Ubuntu APT  2) official Stable  3) official Mainline\n' >&2
      read -r -p 'Channel: ' choice || return 1
      case "$choice" in 1) echo distro ;; 2) echo stable ;; 3) echo mainline ;; *) return 1 ;; esac ;;
    nodejs)
      printf 'Node.js LTS: 1) 26 (Active)  2) 24 (Maintenance)  3) 22 (Maintenance)\n' >&2
      read -r -p 'Branch: ' choice || return 1
      case "$choice" in 1) echo 26 ;; 2) echo 24 ;; 3) echo 22 ;; *) return 1 ;; esac ;;
    golang)
      printf 'Go: 1) 1.27 (latest)  2) 1.26 (security-maintained)\n' >&2
      read -r -p 'Branch: ' choice || return 1
      case "$choice" in 1) echo 1.27 ;; 2) echo 1.26 ;; *) return 1 ;; esac ;;
    redis)
      printf 'Redis: 1) Ubuntu APT  2) official signed Redis APT\n' >&2
      read -r -p 'Channel: ' choice || return 1
      case "$choice" in 1) echo distro ;; 2) echo official ;; *) return 1 ;; esac ;;
    composer)
      printf 'Composer: 1) stable  2) lts\n' >&2
      read -r -p 'Channel: ' choice || return 1
      case "$choice" in 1) echo stable ;; 2) echo lts ;; *) return 1 ;; esac ;;
    *) return 1 ;;
  esac
}
php_extension_menu() {
  printf '\nPHP Extensions (PECL snapshots, compiled per PHP version)\n'
  printf '  1) List available modules  2) List active modules\n'
  printf '  3) Install extension      4) Update extension\n'
  printf '  5) Enable extension       6) Disable extension\n'
  printf '  0) Back\n'
  local choice minor ext opts=() answer
  read -r -p 'Choose: ' choice || return 0
  case "$choice" in
    0) return 0 ;;
    1) bash "$HERE/ivps.sh" php ext catalog; return 0 ;;
    2|3|4|5|6) ;;
    *) printf 'Invalid choice.\n'; return 0 ;;
  esac
  printf 'PHP version: 1) 8.5  2) 8.4  3) 8.3\n'
  read -r -p 'Choose: ' answer || return 0
  case "$answer" in
    1) minor=8.5 ;; 2) minor=8.4 ;; 3) minor=8.3 ;;
    *) printf 'Invalid version.\n'; return 0 ;;
  esac
  if [[ "$choice" == 2 ]]; then
    bash "$HERE/ivps.sh" php ext list "$minor"
    return 0
  fi
  bash "$HERE/ivps.sh" php ext catalog
  read -r -p 'Extension name (e.g. redis or mongodb): ' ext || return 0
  [[ "$ext" =~ ^[a-z][a-z0-9_]{1,39}$ ]] || {
    printf 'Invalid extension name.\n'
    return 0
  }
  printf 'Restart PHP-FPM after the change? This can interrupt requests. [y/N]: '
  read -r answer || return 0
  if [[ "$answer" == y || "$answer" == Y ]]; then opts+=(--restart-fpm); fi
  if [[ "$ext" == xdebug || "$ext" == pcov ]]; then
    printf 'Developer-only module; use it on a non-production system. Allow? [y/N]: '
    read -r answer || return 0
    [[ "$answer" == y || "$answer" == Y ]] || return 0
    opts+=(--allow-dev)
  fi
  case "$choice" in
    3) call_ivps php ext install "$ext" "$minor" "${opts[@]}" ;;
    4) call_ivps php ext update "$ext" "$minor" "${opts[@]}" ;;
    5) call_ivps php ext enable "$ext" "$minor" "${opts[@]}" ;;
    6) call_ivps php ext disable "$ext" "$minor" "${opts[@]}" ;;
  esac
}
menu_action() {
  local operation="$1" product version
  product="$(choose_product)" || return 0
  case "$product" in
    php|postgresql|mariadb|mysql|mongodb|composer|nginx|redis|nodejs|golang)
      version="$(choose_version "$product")" || { echo 'Canceled.'; return 0; } ;;
    *) version='' ;;
  esac
  case "$product" in
    php)
      if [[ "$operation" == install ]]; then
        call_ivps install php "$version" --global
      else
        call_ivps update php "$version"
      fi ;;
    postgresql|mariadb)
      # No automatic major migration; the branch selection is explicit.
      if [[ "$operation" == update ]]; then
        if [[ "$product" == postgresql && "$version" == 14 ]]; then
          call_ivps update postgresql 14 --allow-eol --allow-service-restart --backup-confirmed
        else
          call_ivps update "$product" "$version" --allow-service-restart --backup-confirmed
        fi
      elif [[ "$product" == postgresql && "$version" == 14 ]]; then
        printf 'WARNING: PostgreSQL 14 is EOL and must only be used for legacy systems.\n'
        call_ivps install postgresql 14 --allow-eol
      else
        call_ivps install "$product" "$version"
      fi ;;
    nginx)
      if [[ "$version" == distro ]]; then
        call_ivps "$operation" nginx
      elif [[ "$operation" == update ]]; then
        call_ivps update nginx "$version" --allow-service-restart
      else
        call_ivps install nginx "$version"
      fi ;;
    mysql)
      if [[ "$version" == distro ]]; then
        if [[ "$operation" == update ]]; then
          call_ivps update mysql --allow-service-restart
        else call_ivps install mysql; fi
      elif [[ "$operation" == update ]]; then
        call_ivps update mysql "$version" --allow-service-restart --backup-confirmed
      else
        call_ivps install mysql "$version"
      fi ;;
    mongodb|redis)
      if [[ "$product" == redis && "$version" == distro ]]; then
        if [[ "$operation" == update ]]; then
          call_ivps update redis --allow-service-restart
        else call_ivps install redis; fi
      elif [[ "$operation" == update ]]; then
        call_ivps update "$product" "$version" --allow-service-restart --backup-confirmed
      else
        call_ivps install "$product" "$version"
      fi ;;
    nodejs|golang)
      if [[ "$operation" == install ]]; then
        call_ivps install "$product" "$version" --global
      else
        call_ivps update "$product" "$version"
      fi ;;
    docker)
      if [[ "$operation" == update ]]; then
        call_ivps update docker --allow-service-restart
      else call_ivps install docker; fi ;;
    redis)
      if [[ "$operation" == update ]]; then
        call_ivps update redis --allow-service-restart
      else call_ivps install redis; fi ;;
    *)
      call_ivps "$operation" "$product" ;;
  esac
}
while true; do
  printf '\n====================================================\n'
  printf '  Iran VPS Packages | IVPS Manager\n'
  printf '====================================================\n'
  printf '  1) Install package           نصب\n'
  printf '  2) Update package            آپدیت\n'
  printf '  3) Show supported versions   نسخه‌ها\n'
  printf '  4) Show current status       وضعیت\n'
  printf '  5) Global PHP version        نسخه سراسری PHP\n'
  printf '  6) Doctor                    عیب‌یابی\n'
  printf '  7) Self-update IVPS          آپدیت ابزار\n'
  printf '  8) PHP extensions            اکستنشن‌های PHP\n'
  printf '  0) Exit\n\n'
  selection=''
  read -r -p 'Select: ' selection || exit 0
  case "$selection" in
    1) menu_action install ;;
    2) menu_action update ;;
    3) call_ivps versions ;;
    4) call_ivps status php ;;
    5)
      printf 'Global PHP: 1) PHP 8.5  2) PHP 8.4  3) PHP 8.3  4) Unset  0) Cancel\n'
      read -r -p 'Select: ' choice || exit 0
      case "$choice" in
        1) call_ivps php use 8.5 ;;
        2) call_ivps php use 8.4 ;;
        3) call_ivps php use 8.3 ;;
        4) call_ivps php unset ;;
        0) : ;;
        *) printf 'Invalid selection.\n' ;;
      esac ;;
    6) call_ivps doctor ;;
    7) call_ivps self-update ;;
    8) php_extension_menu ;;
    0) exit 0 ;;
    *) printf 'Invalid selection.\n' ;;
  esac
done
