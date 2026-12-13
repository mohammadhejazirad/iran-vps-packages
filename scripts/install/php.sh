#!/usr/bin/env bash
# Compile a VERIFIED official PHP.net source archive from a versioned GitHub
# snapshot. Keep 8.3, 8.4 and 8.5 isolated; never change /usr/bin/php.
set -Eeuo pipefail

bundle=""
if (( $# != 0 )); then
  [[ $# == 2 && "$1" == --from-dir && -d "$2" ]] || {
    echo 'Usage: installer.sh [--from-dir DIRECTORY]' >&2; exit 2;
  }
  bundle="$(cd -- "$2" && pwd -P)"
fi
copy_asset() {
  local name="$1"
  [[ -f "$bundle/$name" && ! -L "$bundle/$name" ]] || {
    echo "Missing or nonregular bundle asset: $name" >&2; return 1;
  }
  cp -- "$bundle/$name" "$work/$name"
}
# Require exactly the expected filenames before sha256sum reads any pathname.
verify_hash_list() (
  cd "$work"
  local actual expected
  if [[ -n "${IVPS_SHA256SUMS_DIGEST:-}" ]]; then
    [[ "$IVPS_SHA256SUMS_DIGEST" =~ ^[0-9a-f]{64}$ ]] || exit 1
    printf '%s  SHA256SUMS\n' "$IVPS_SHA256SUMS_DIGEST" | sha256sum --strict -c -
  fi
  actual="$(LC_ALL=C awk '
    length($1) != 64 || $1 ~ /[^0-9a-f]/ || NF != 2 || $2 !~ /^[A-Za-z0-9.+_:-]+$/ {bad=1}
    {print $2}
    END {exit bad}
  ' SHA256SUMS | LC_ALL=C sort)"
  expected="$(printf '%s\n' "$@" | LC_ALL=C sort)"
  [[ "$actual" == "$expected" ]] || { echo 'Unexpected checksum asset set' >&2; exit 1; }
  sha256sum -c SHA256SUMS --strict
)

umask 022
REPO='mohammadhejazirad/iran-vps-packages'
PHP_MINOR="${PHP_MINOR:-8.4}"
PHP_VERSION="${PHP_VERSION:-}"
[[ "$PHP_MINOR" =~ ^8\.(3|4|5)$ ]] || { echo "Choose PHP_MINOR=8.3, 8.4 or 8.5" >&2; exit 2; }
[[ -z "$PHP_VERSION" || "$PHP_VERSION" =~ ^8\.(3|4|5)\.[0-9]+$ ]] || exit 2
[[ -z "$PHP_VERSION" || "$PHP_VERSION" == "$PHP_MINOR".* ]] || exit 2
[[ "$EUID" -eq 0 ]] || { echo "Run as root with sudo." >&2; exit 2; }
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble ]] || {
  echo "Only Ubuntu Server 24.04 (noble) is supported" >&2; exit 2;
}
[[ "$(dpkg --print-architecture)" == amd64 ]] || {
  echo "Only amd64 is supported" >&2; exit 2;
}
for cmd in jq gpg sha256sum tar dpkg apt-get flock systemctl timeout; do
  command -v "$cmd" >/dev/null || { echo "Missing prerequisite: $cmd" >&2; exit 2; }
done
[[ -n "$bundle" ]] || command -v curl >/dev/null || { echo "Missing curl" >&2; exit 2; }
exec 9>"/var/lock/ivps-official-php-install.lock"
flock -n 9 || { echo "Another official PHP installation is in progress" >&2; exit 1; }

case "$PHP_MINOR" in
  8.3) approved=(1198C0117593497A5EC5C199286AF1F9897469DC AFD8691FDAEDF03BDF6E460563F15A9B715376CA C28D937575603EB4ABB725861C0779DC5C0A9DE4) ;;
  8.4) approved=(AFD8691FDAEDF03BDF6E460563F15A9B715376CA 9D7F99A0CB8F05C8A6958D6256A97AF7600A39A6 0616E93D95AF471243E26761770426E17EBBB3DD) ;;
  8.5) approved=(1198C0117593497A5EC5C199286AF1F9897469DC 49D9AF6BC72A80D6691719C8AA23F5BE9C7097D4 D95C03BC702BE9515344AE3374E44BC9067701A5) ;;
esac

work="$(mktemp -d)"
new_install=""
committed=0
rollback_needed=0
candidate_pid=""
rollback_ok=1
cleanup() {
  local status=$?
  trap - EXIT INT TERM
  set +e
  if [[ -n "$candidate_pid" ]]; then
    kill "$candidate_pid" 2>/dev/null
    wait "$candidate_pid" 2>/dev/null
  fi
  if (( rollback_needed && ! committed )); then
    echo "PHP-FPM activation did not complete; restoring the preceding state" >&2
    if [[ -n "$previous" ]]; then
      ln -s -- "$previous" "$root/.rollback.$$.tmp" &&
        mv -Tf -- "$root/.rollback.$$.tmp" "$root/current" || rollback_ok=0
    else
      rm -f -- "$root/current" || rollback_ok=0
    fi
    if (( rollback_ok && was_active )); then
      systemctl restart "$unit" || rollback_ok=0
      systemctl is-active --quiet "$unit" || rollback_ok=0
    elif (( rollback_ok )); then
      systemctl stop "$unit" || rollback_ok=0
    fi
    if (( enable_attempted )) && [[ "$enabled_before" == disabled ]]; then
      systemctl disable "$unit" >/dev/null || rollback_ok=0
    fi
    if (( ! rollback_ok )); then
      echo "Automatic recovery could not be verified; both release directories were retained. Check $unit and $root/current." >&2
    fi
    rm -f -- "$temp_link" "$root/.rollback.$$.tmp"
  fi
  if (( ! committed && rollback_ok )) && [[ -n "$new_install" ]]; then
    case "$new_install" in
      /opt/iran-vps/php/8.[345]/releases/8.[345].*-r2) rm -rf -- "$new_install" ;;
    esac
  fi
  rm -rf -- "$work"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -m 0700 "$work/gnupg"
api="https://api.github.com/repos/$REPO/releases"
api_headers=()
if [[ -n "${GH_TOKEN:-}" ]]; then
  api_headers=(-H "Authorization: Bearer $GH_TOKEN")
fi
api_get() {
  curl --proto '=https' --tlsv1.2 -fSs --retry 4 --connect-timeout 20 --max-time 120 \
    "${api_headers[@]}" "$1" -o "$work/release.json"
}
if [[ -n "$bundle" ]]; then
  copy_asset manifest.json
  installed_version="$(jq -er '.version | strings' "$work/manifest.json")"
  [[ -z "$PHP_VERSION" || "$PHP_VERSION" == "$installed_version" ]] || exit 1
  PHP_VERSION="$installed_version"
elif [[ -z "$PHP_VERSION" ]]; then
  api_get "$api?per_page=100"
  PHP_VERSION="$(jq -er --arg minor "$PHP_MINOR" '
    [.[] | select(.draft == false and .prerelease == false)
      | .tag_name | select(test("^php-src-8[.][345][.][0-9]+$"))
      | select(startswith("php-src-"+$minor+".")) | sub("^php-src-";"")
      | split(".") | map(tonumber)]
    | sort | last | if . == null then empty else join(".") end
  ' "$work/release.json")" || { echo "No published official PHP $PHP_MINOR source release" >&2; exit 1; }
fi
[[ "$PHP_VERSION" =~ ^8\.(3|4|5)\.[0-9]+$ && "$PHP_VERSION" == "$PHP_MINOR".* ]] || exit 1
tag="php-src-$PHP_VERSION"
file="php-$PHP_VERSION.tar.xz"
if [[ -z "$bundle" ]]; then
  api_get "$api/tags/$tag"
  jq -e --arg tag "$tag" '.tag_name==$tag and .draft==false and .prerelease==false and (.assets|length==5)' \
    "$work/release.json" >/dev/null
fi
download_asset() {
  local name="$1" url
  if [[ -n "$bundle" ]]; then copy_asset "$name"; return; fi
  url="$(jq -er --arg name "$name" '
    [.assets[] | select(.name == $name) | .browser_download_url]
    | if length == 1 then .[0] else empty end
  ' "$work/release.json")"
  [[ "$url" == "https://github.com/$REPO/releases/download/$tag/$name" ]] || {
    echo "Untrusted release asset URL for $name" >&2; exit 1;
  }
  curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fLSs \
    --retry 4 --connect-timeout 20 --max-time 900 "$url" -o "$work/$name"
}
for name in "$file" "$file.asc" php-release-signer.asc SHA256SUMS manifest.json; do
  download_asset "$name"
done
verify_hash_list "$file" "$file.asc" php-release-signer.asc
jq -e --arg tag "$tag" --arg version "$PHP_VERSION" --arg minor "$PHP_MINOR" --arg filename "$file" '
  .schema == 2 and .family == "php" and .distribution == "official-php-net-source"
  and .release_tag == $tag and .version == $version and .minor == $minor
  and .source_file == $filename and
  (.source_url == ("https://www.php.net/distributions/"+$filename)) and
  (.source_sha256 | test("^[a-f0-9]{64}$")) and
  (.signer_fingerprint | test("^[A-F0-9]{40}$"))
' "$work/manifest.json" >/dev/null || exit 1
hash="$(jq -r '.source_sha256' "$work/manifest.json")"
[[ "$(sha256sum "$work/$file" | cut -d' ' -f1)" == "$hash" ]] || {
  echo "Official PHP source digest differs from release manifest" >&2; exit 1;
}
signer="$(gpg --batch --show-keys --with-colons "$work/php-release-signer.asc" |
  awk -F: '$1=="fpr" {print $10;exit}')"
[[ "$signer" == "$(jq -r '.signer_fingerprint' "$work/manifest.json")" ]] || exit 1
allowed=0
for fp in "${approved[@]}"; do
  [[ "$signer" != "$fp" ]] || allowed=1
done
(( allowed == 1 )) || { echo "Unapproved official PHP branch signing key" >&2; exit 1; }
gpg --batch --homedir "$work/gnupg" --import "$work/php-release-signer.asc" >/dev/null 2>&1
gpg --batch --homedir "$work/gnupg" --status-fd 1 \
  --verify "$work/$file.asc" "$work/$file" > "$work/signature-status.txt" || {
  echo "Upstream PHP GPG signature invalid" >&2; exit 1;
}
primary="$(awk '/^\[GNUPG:\] VALIDSIG / {print $NF;exit}' "$work/signature-status.txt")"
[[ "$primary" == "$signer" ]] || { echo "Unexpected PHP signature signer" >&2; exit 1; }
echo "Verified upstream PHP $PHP_VERSION source, SHA-256 and release-manager GPG signature."

root="/opt/iran-vps/php/$PHP_MINOR"
prefix="$root/releases/$PHP_VERSION-r2"
unit="ivps-php${PHP_MINOR//./}.service"
socket="${PHP_FPM_SOCKET:-/run/ivps-php${PHP_MINOR//./}/fpm.sock}"
[[ "$socket" == /* ]] || { echo "PHP_FPM_SOCKET must be an absolute path" >&2; exit 2; }
probe="$prefix/share/iran-vps/fpm-health.php"
fpm_ready() {
  local socket="$1" response i
  for ((i=0;i<20;i++)); do
    if [[ -S "$socket" ]] && response="$(
      REQUEST_METHOD=GET SCRIPT_FILENAME="$probe" SCRIPT_NAME=/fpm-health.php \
        timeout 2 cgi-fcgi -bind -connect "$socket" 2>/dev/null
    )" && grep -Fxq "$PHP_VERSION:opcache" <<<"$response"; then
      return 0
    fi
    sleep 1
  done
  return 1
}
if [[ -e "$prefix" || -L "$prefix" ]]; then
  if [[ ! -L "$prefix" && -L "$root/current" && "$(readlink "$root/current")" == "$prefix" ]] &&
     [[ -x "$prefix/bin/php" && -f "$probe" ]] &&
     command -v cgi-fcgi >/dev/null && systemctl is-active --quiet "$unit" &&
     [[ "$("$prefix/bin/php" "$probe")" == "$PHP_VERSION:opcache" ]] && fpm_ready "$socket"; then
    echo "PHP $PHP_VERSION with OPcache is already active. No rebuild or restart was needed."
    exit 0
  fi
  echo "PHP target exists but is not the verified active release: $prefix. Refusing to overwrite." >&2
  exit 1
fi

# All installed PHP interpreter code is compiled from php.net sources.
# Build toolchain and third-party *library dependencies* come from configured
# Ubuntu OS repositories; no Sury PHP package or nonofficial PHP mirror is used.
deps=(
  build-essential pkg-config autoconf bison re2c xz-utils ca-certificates
  libxml2-dev libssl-dev libcurl4-openssl-dev libsqlite3-dev
  libonig-dev libzip-dev libicu-dev libpq-dev
  libpng-dev libjpeg-dev libfreetype6-dev libreadline-dev
  libargon2-dev libsodium-dev libfcgi-bin
)
export DEBIAN_FRONTEND=noninteractive LC_ALL=C
apt-get update
apt-get -s install -y --no-install-recommends "${deps[@]}" > "$work/apt-plan.txt"
if grep -q '^Remv ' "$work/apt-plan.txt"; then
  echo "APT would remove an installed package; aborting" >&2
  exit 1
fi
apt-get --no-remove install -y --no-install-recommends "${deps[@]}"

mkdir -p "$root/releases"
new_install="$prefix"
mkdir -p "$work/source"
tar -xJf "$work/$file" --strip-components=1 -C "$work/source"
cd "$work/source"
configure_opts=(
  "--prefix=$prefix"
  "--with-config-file-path=$prefix/etc"
  "--with-config-file-scan-dir=$prefix/etc/conf.d"
  --enable-fpm --with-fpm-user=www-data --with-fpm-group=www-data
  --enable-mbstring --enable-bcmath --enable-intl
  --enable-sockets --enable-pcntl --enable-exif
  --with-curl --with-openssl --with-zlib --with-zip
  --with-pdo-mysql=mysqlnd --with-mysqli=mysqlnd
  --with-pgsql --with-pdo-pgsql
  --with-sqlite3 --with-pdo-sqlite
  --enable-gd --with-jpeg --with-freetype
  --with-readline --with-password-argon2 --with-sodium
)
# PHP 8.5 has built-in OPcache: --enable-opcache is removed.
[[ "$PHP_MINOR" == 8.5 ]] || configure_opts+=(--enable-opcache)
./configure "${configure_opts[@]}"
jobs="$(nproc)"
(( jobs <= 4 )) || jobs=4
make -j "$jobs"
make install
test -x "$prefix/bin/php"
test -x "$prefix/sbin/php-fpm"
[[ "$("$prefix/bin/php" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')" == "$PHP_MINOR" ]] || exit 1
"$prefix/bin/php" -m > "$work/modules"
for ext in curl mbstring xml zip bcmath intl mysqli pdo_mysql pdo_pgsql pdo_sqlite gd openssl; do
  grep -Fxi "$ext" "$work/modules" >/dev/null || {
    echo "Missing required official-source PHP extension: $ext" >&2; exit 1;
  }
done

install -d -m 0755 "$prefix/etc/conf.d" /etc/iran-vps/php/"$PHP_MINOR"
cp php.ini-production "$prefix/etc/php.ini"
if [[ "$PHP_MINOR" != 8.5 ]]; then
  printf '\n%s\n' '; Load official OPcache extension' 'zend_extension=opcache' >> "$prefix/etc/php.ini"
fi

# Probe with the same ini and modules before changing the active release. The
# helper throws away all request data and contains no application or secrets.
install -d -m 0755 "$prefix/share/iran-vps"
cat > "$probe" <<'PROBE'
<?php
header('Content-Type: text/plain');
echo PHP_VERSION, ':', function_exists('opcache_get_status') ? 'opcache' : 'missing', "\n";
PROBE
[[ "$("$prefix/bin/php" "$probe")" == "$PHP_VERSION:opcache" ]] || {
  echo "Exact PHP version or OPcache failed its CLI check" >&2; exit 1;
}
cat > "$work/preflight.conf" <<FPM
[global]
error_log = $work/preflight.log
daemonize = no
[probe]
user = www-data
group = www-data
listen = $work/fpm.sock
pm = static
pm.max_children = 1
FPM
"$prefix/sbin/php-fpm" --nodaemonize --fpm-config "$work/preflight.conf" 9>&- >"$work/preflight-start.log" 2>&1 &
candidate_pid=$!
if ! fpm_ready "$work/fpm.sock"; then
  cat "$work/preflight-start.log" >&2
  echo "Candidate FPM did not answer an isolated FastCGI request; current was not touched." >&2
  exit 1
fi
kill "$candidate_pid"
wait "$candidate_pid" || true
candidate_pid=""

# Never change the OS php alternative. Keep all minor branches side-by-side.
# Service listens on a private, version-specific Unix socket (no public port).
service_dir="/etc/iran-vps/php/$PHP_MINOR"
if [[ ! -e "$service_dir/fpm.conf" ]]; then
  cat > "$service_dir/fpm.conf" <<FPM
[global]
pid = /run/ivps-php${PHP_MINOR//./}/php-fpm.pid
error_log = /var/log/ivps-php${PHP_MINOR//./}.log
daemonize = no
[www]
user = www-data
group = www-data
listen = /run/ivps-php${PHP_MINOR//./}/fpm.sock
listen.owner = www-data
listen.group = www-data
listen.mode = 0660
pm = dynamic
pm.max_children = 5
pm.start_servers = 2
pm.min_spare_servers = 1
pm.max_spare_servers = 3
FPM
fi
unit_path="/etc/systemd/system/$unit"
if [[ ! -e "$unit_path" ]]; then
  cat > "$unit_path" <<UNIT
[Unit]
Description=Official PHP.net $PHP_MINOR FastCGI Process Manager (Iran VPS Packages)
After=network.target
[Service]
Type=simple
ExecStart=$root/current/sbin/php-fpm --nodaemonize --fpm-config $service_dir/fpm.conf
RuntimeDirectory=ivps-php${PHP_MINOR//./}
RuntimeDirectoryMode=0755
PrivateTmp=true
NoNewPrivileges=true
ProtectSystem=full
ProtectKernelTunables=true
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
fi
[[ ! -d "$root/current" || -L "$root/current" ]] || {
  echo "Refusing to replace a real current directory" >&2; exit 1;
}
previous=""
[[ ! -L "$root/current" ]] || previous="$(readlink "$root/current")"
temp_link="$root/.current.$$.tmp"
# Check the actual service config before the cutover. Custom pools may set
# PHP_FPM_SOCKET to the documented test socket for this minor.
"$prefix/sbin/php-fpm" --test --fpm-config "$service_dir/fpm.conf"
systemctl daemon-reload
was_active=0
if systemctl is-active --quiet "$unit"; then was_active=1; fi
enabled_before="$(systemctl is-enabled "$unit" 2>/dev/null || true)"
enable_attempted=0
ln -s -- "$prefix" "$temp_link"
rollback_needed=1
mv -Tf -- "$temp_link" "$root/current"
systemctl restart "$unit"
systemctl is-active --quiet "$unit"
fpm_ready "$socket" || { echo "Active socket did not serve PHP $PHP_VERSION with OPcache" >&2; exit 1; }
enable_attempted=1
systemctl enable "$unit"
committed=1
echo "Installed official PHP.net source $PHP_VERSION under $prefix"
echo "CLI: $root/current/bin/php"
echo "PHP-FPM: $unit"
echo "Unix socket: $socket"
echo "System-wide /usr/bin/php was NOT changed."
