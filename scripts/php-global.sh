#!/usr/bin/env bash
# Manage ONLY the optional, iran-vps-packages-owned global PHP launcher.
# Never modify /usr/bin/php, update-alternatives, or an unmanaged executable.
set -Eeuo pipefail
umask 022

state_dir=/etc/iran-vps/php
state_file="$state_dir/default"
launcher=/usr/local/bin/php
marker='# managed-by: iran-vps-packages php-global'

fail() { printf 'ivps PHP global: %s\n' "$*" >&2; exit 1; }
supported() { [[ "$1" =~ ^8\.(3|4|5)$ ]]; }
managed() {
  [[ -f "$launcher" && ! -L "$launcher" ]] &&
    grep -Fxq "$marker" "$launcher"
}
current() {
  if [[ -r "$state_file" ]]; then
    local minor
    IFS= read -r minor < "$state_file" || true
    if supported "$minor"; then
      printf '%s\n' "$minor"
    else
      printf 'invalid\n'
    fi
  else
    printf 'unset\n'
  fi
}
case "${1:-}" in
  status)
    printf 'IVPS managed global PHP: %s\n' "$(current)"
    if managed; then
      printf 'Launcher: %s (managed)\n' "$launcher"
    elif [[ -e "$launcher" || -L "$launcher" ]]; then
      printf 'Launcher: %s (unmanaged, untouched)\n' "$launcher"
    else
      printf 'Launcher: absent; system PHP may still be available through /usr/bin/php\n'
    fi
    ;;
  use)
    [[ "$#" == 2 ]] || fail 'Usage: php-global.sh use 8.3|8.4|8.5'
    minor="$2"
    supported "$minor" || fail 'Supported versions: 8.3, 8.4, 8.5'
    [[ "$EUID" == 0 ]] || fail 'Run as root/sudo'
    binary="/opt/iran-vps/php/$minor/current/bin/php"
    [[ -x "$binary" ]] || fail "Version $minor is not installed; run ivps install php $minor"
    reported="$("$binary" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null)" ||
      fail "PHP $minor did not execute"
    [[ "$reported" == "$minor" ]] || fail "PHP version mismatch: $reported"
    if [[ -e "$launcher" || -L "$launcher" ]]; then
      managed || fail "$launcher already exists and is not owned by IVPS"
    fi
    [[ ! -L "$state_dir" && ! -L "$state_file" ]] ||
      fail 'Refusing to overwrite symlinked state'
    install -d -m 0755 "$state_dir"
    tmp_state="$(mktemp "$state_dir/.default.XXXXXXXX")"
    tmp_launcher="$(mktemp /usr/local/bin/.ivps-php.XXXXXXXX)"
    trap 'rm -f -- "$tmp_state" "$tmp_launcher"' EXIT
    printf '%s\n' "$minor" > "$tmp_state"
    chmod 0644 "$tmp_state"
    cat > "$tmp_launcher" <<'LAUNCHER'
#!/usr/bin/env bash
# managed-by: iran-vps-packages php-global
set -Eeuo pipefail
IFS= read -r minor < /etc/iran-vps/php/default || exit 1
case "$minor" in
  8.3|8.4|8.5) ;;
  *) echo 'IVPS PHP version state is invalid' >&2; exit 1 ;;
esac
exec "/opt/iran-vps/php/$minor/current/bin/php" "$@"
LAUNCHER
    chmod 0755 "$tmp_launcher"
    bash -n "$tmp_launcher"
    # Commit version selection first; the launcher always reads this file.
    mv -fT -- "$tmp_state" "$state_file"
    mv -fT -- "$tmp_launcher" "$launcher"
    "$launcher" -v
    printf 'Global PHP now selects %s via %s\n' "$minor" "$launcher"
    printf 'Existing /usr/bin/php and FPM/Nginx configurations were not changed.\n'
    ;;
  unset)
    [[ "$#" == 1 ]] || fail 'Usage: php-global.sh unset'
    [[ "$EUID" == 0 ]] || fail 'Run as root/sudo'
    if [[ -e "$launcher" || -L "$launcher" ]]; then
      managed || fail "Unmanaged $launcher; refusing to remove"
      rm -f -- "$launcher"
    fi
    [[ ! -L "$state_file" ]] || fail "State symlink is unsafe: $state_file"
    rm -f -- "$state_file"
    printf 'IVPS global PHP removed; /usr/bin/php is untouched.\n'
    ;;
  *)
    fail 'Usage: php-global.sh {use 8.3|8.4|8.5|status|unset}'
    ;;
esac
