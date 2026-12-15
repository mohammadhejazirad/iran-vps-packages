#!/usr/bin/env bash
# Compile a VERIFIED official PHP.net source archive from a versioned GitHub
# snapshot. Keep 8.3, 8.4 and 8.5 isolated; never change /usr/bin/php.
set -Eeuo pipefail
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
for cmd in curl jq gpg sha256sum tar dpkg apt-get flock systemctl; do
  command -v "$cmd" >/dev/null || { echo "Missing prerequisite: $cmd" >&2; exit 2; }
done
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
cleanup() {
  status=$?
  if [[ "$committed" == 0 && -n "$new_install" ]]; then
    case "$new_install" in
      /opt/iran-vps/php/8.[345]/releases/8.[345].*) rm -rf -- "$new_install" ;;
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
# GitHub Actions shared runner IPs are often rate-limited. Authenticate API
# metadata requests when GH_TOKEN is present; users on ordinary VPS may use
# the unauthenticated public API. Never pass this token to asset redirects.
api_headers=()
if [[ -n "${GH_TOKEN:-}" ]]; then
  api_headers=(-H "Authorization: Bearer $GH_TOKEN")
fi
# Other product mirrors share this repository; a single 100-release API page
# can omit still-supported PHP branches after enough Node/Go/DB snapshots.
: > "$work/releases.ndjson"
for page in {1..20}; do
  curl --proto '=https' --tlsv1.2 -fSs \
    --retry 4 --connect-timeout 20 --max-time 120 \
    "${api_headers[@]}" "$api?per_page=100&page=$page" -o "$work/page.json"
  jq -e 'type == "array"' "$work/page.json" >/dev/null || exit 1
  jq -c '.[]' "$work/page.json" >> "$work/releases.ndjson"
  [[ "$(jq length "$work/page.json")" == 100 ]] || break
done
jq -s '.' "$work/releases.ndjson" > "$work/releases.json"

if [[ -z "$PHP_VERSION" ]]; then
  # API output is versioned and releases with other product families are ignored.
  PHP_VERSION="$(jq -er --arg minor "$PHP_MINOR" '
    [.[] | select(.draft == false and .prerelease == false)
      | .tag_name | select(startswith("php-src-"+$minor+"."))]
    | map(sub("^php-src-";""))
    | map(split(".") | map(tonumber))
    | sort | last | join(".") // empty
  ' "$work/releases.json")" || { echo "No published official PHP $PHP_MINOR source release" >&2; exit 1; }
fi
tag="php-src-$PHP_VERSION"
# Same-minor patch updates only: never replace a newer PHP patch with an older
# mirror snapshot, even if the source publication service is temporarily stale.
active_bin="/opt/iran-vps/php/$PHP_MINOR/current/bin/php"
if [[ -x "$active_bin" ]]; then
  active_patch="$("$active_bin" -r 'echo PHP_VERSION;' 2>/dev/null || true)"
  if [[ "$active_patch" =~ ^8[.](3|4|5)[.][0-9]+$ ]]; then
    [[ "$active_patch" == "$PHP_MINOR".* ]] || {
      echo "Active PHP branch conflicts with $PHP_MINOR" >&2; exit 1;
    }
    if dpkg --compare-versions "$active_patch" gt "$PHP_VERSION"; then
      echo "Refusing PHP downgrade $active_patch -> $PHP_VERSION" >&2; exit 1;
    fi
  fi
fi
# Skip a repeated installation of the currently active healthy patch.
existing_root="/opt/iran-vps/php/$PHP_MINOR"
existing_prefix="$existing_root/releases/$PHP_VERSION"
if [[ -x "$existing_prefix/bin/php" && -L "$existing_root/current" &&
      "$(readlink -f "$existing_root/current")" == "$existing_prefix" ]]; then
  existing_minor="$("$existing_prefix/bin/php" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null || true)"
  if [[ "$existing_minor" == "$PHP_MINOR" ]] &&
     systemctl is-active --quiet "ivps-php${PHP_MINOR//./}"; then
    echo "PHP $PHP_VERSION already installed and healthy; no rebuild needed."
    echo "CLI: $existing_root/current/bin/php"
    exit 0
  fi
fi
jq --arg tag "$tag" '[.[] | select(.tag_name==$tag and .draft==false and .prerelease==false)]
  | if length == 1 then .[0] else empty end' "$work/releases.json" > "$work/release.json"
jq -e '.tag_name and (.assets|length==5)' "$work/release.json" >/dev/null || {
  echo "Official PHP source release missing or incomplete" >&2; exit 1;
}
file="php-$PHP_VERSION.tar.xz"
download_asset() {
  local name="$1" url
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
[[ "$(wc -l < "$work/SHA256SUMS")" == 3 ]] || exit 1
(cd "$work" && sha256sum -c SHA256SUMS)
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

# All installed PHP interpreter code is compiled from php.net sources.
# Build toolchain and third-party *library dependencies* come from configured
# Ubuntu OS repositories; no Sury PHP package or nonofficial PHP mirror is used.
deps=(
  build-essential pkg-config autoconf bison re2c xz-utils ca-certificates
  libxml2-dev libssl-dev libcurl4-openssl-dev libsqlite3-dev
  libonig-dev libzip-dev libicu-dev libpq-dev
  libpng-dev libjpeg-dev libfreetype6-dev libreadline-dev
  libargon2-dev libsodium-dev libxslt1-dev libgmp-dev libbz2-dev
)
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -s install -y --no-install-recommends "${deps[@]}" > "$work/apt-plan.txt"
if grep -q '^Remv ' "$work/apt-plan.txt"; then
  echo "APT would remove an installed package; aborting" >&2
  exit 1
fi
apt-get install -y --no-install-recommends "${deps[@]}"

root="/opt/iran-vps/php/$PHP_MINOR"
prefix="$root/releases/$PHP_VERSION"
[[ ! -e "$prefix" && ! -L "$prefix" ]] || {
  echo "PHP $PHP_VERSION target already exists; refusing to overwrite: $prefix" >&2; exit 1;
}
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
  --enable-soap --with-xsl --with-gmp --with-bz2
  --enable-ftp --enable-calendar --enable-shmop
  --enable-sysvmsg --enable-sysvsem --enable-sysvshm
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
for ext in curl mbstring xml zip bcmath intl mysqli pdo_mysql pdo_pgsql pdo_sqlite gd openssl soap xsl gmp bz2 ftp calendar shmop sysvmsg sysvsem sysvshm; do
  grep -Fxi "$ext" "$work/modules" >/dev/null || {
    echo "Missing required official-source PHP extension: $ext" >&2; exit 1;
  }
done

install -d -m 0755 "$prefix/etc/conf.d" /etc/iran-vps/php/"$PHP_MINOR"
cp php.ini-production "$prefix/etc/php.ini"

# Preserve IVPS-managed PECL extension activation across same-PHP-minor PATCH
# upgrades. Reject the new PHP patch before activation if any module fails its
# ABI/load check. Never copy or replace unmanaged INI entries.
old_release="$(readlink -f "$root/current" 2>/dev/null || true)"
if [[ -n "$old_release" && -d "$old_release/etc/conf.d" ]]; then
  for source_ini in "$old_release"/etc/conf.d/20-ivps-*.ini; do
    [[ -f "$source_ini" && ! -L "$source_ini" ]] || continue
    grep -Fxq '; managed-by: iran-vps-packages php-ext' "$source_ini" || continue
    destination="$prefix/etc/conf.d/$(basename "$source_ini")"
    [[ ! -e "$destination" && ! -L "$destination" ]] || {
      echo "Conflicting extension INI on PHP patch update: $destination" >&2; exit 1;
    }
    install -m 0644 "$source_ini" "$destination"
    ext_name="$(basename "$source_ini")"
    ext_name="${ext_name#20-ivps-}"
    ext_name="${ext_name%.ini}"
    "$prefix/bin/php" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$ext_name" || {
      echo "Extension $ext_name fails on PHP patch $PHP_VERSION; previous PHP kept active" >&2
      exit 1
    }
  done
fi
if [[ "$PHP_MINOR" != 8.5 ]]; then
  printf '\\n; Load official OPcache extension\\nzend_extension=opcache\\n' >> "$prefix/etc/php.ini"
fi

# Never change the OS php alternative. Keep all minor branches side-by-side.
# Service listens on a private, version-specific Unix socket (no public port).
unit="ivps-php${PHP_MINOR//./}.service"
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
ln -s "$prefix" "$temp_link"
mv -Tf "$temp_link" "$root/current"
systemctl daemon-reload
if ! systemctl enable --now "$unit" || ! systemctl restart "$unit"; then
  echo "FPM health check failed; restoring former active PHP version" >&2
  if [[ -n "$previous" ]]; then
    ln -s "$previous" "$root/.rollback.$$.tmp"
    mv -Tf "$root/.rollback.$$.tmp" "$root/current"
    systemctl restart "$unit" || true
  else
    systemctl disable --now "$unit" || true
    rm -f "$root/current"
  fi
  exit 1
fi
systemctl is-active --quiet "$unit" || exit 1
committed=1
echo "Installed official PHP.net source $PHP_VERSION under $prefix"
echo "CLI: $root/current/bin/php"
echo "PHP-FPM: $unit"
echo "Unix socket: /run/ivps-php${PHP_MINOR//./}/fpm.sock"
echo "System-wide /usr/bin/php was NOT changed."
