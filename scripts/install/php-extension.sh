#!/usr/bin/env bash
# Curated PECL source builds for the isolated IVPS PHP stack (no OS PHP ABI mixing).
set -Eeuo pipefail
umask 022
REPO=mohammadhejazirad/iran-vps-packages
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CATALOG="$HERE/../../data/php-extensions.json"
action="${1:-help}"
[[ "$#" == 0 ]] || shift
die(){ printf 'IVPS PHP extension: %s\n' "$*" >&2; exit 1; }
usage(){
cat <<'HELP'
ivps php ext catalog
ivps php ext list 8.3|8.4|8.5
sudo ivps php ext install redis 8.4 [--restart-fpm]
sudo ivps php ext update mongodb 8.5 [--restart-fpm]
sudo ivps php ext disable redis 8.4 [--restart-fpm]
sudo ivps php ext enable redis 8.4 [--restart-fpm]
sudo ivps php ext install xdebug 8.4 --allow-dev

Compiles verified, stable PECL source mirrored by this GitHub repository
using the *selected IVPS PHP* phpize/php-config. No Sury or OS php-* package.
Ubuntu 24.04 amd64 only until cross-version builds are verified.
PHP-FPM restarts only when --restart-fpm is passed.
HELP
}
minor_ok(){ [[ "$1" =~ ^8\.(3|4|5)$ ]]; }
need_catalog(){
  [[ -f "$CATALOG" ]] || die 'Missing PHP extension catalog; update IVPS'
  jq -e '.schema==1 and (.extensions|type)=="object"' "$CATALOG" >/dev/null ||
    die 'Invalid PHP extension catalog'
}
php_paths(){
  minor_ok "$minor" || die 'Supported PHP versions: 8.3, 8.4, 8.5'
  base="/opt/iran-vps/php/$minor"
  php="$base/current/bin/php"
  phpconfig="$base/current/bin/php-config"
  phpize="$base/current/bin/phpize"
  ini_dir="$base/current/etc/conf.d"
  [[ -x "$php" ]] || die "Missing official-source PHP $minor; install it with ivps"
  [[ "$("$php" -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')" == "$minor" ]] ||
    die 'PHP interpreter does not match requested minor'
}
case "$action" in
  help|-h|--help) usage; exit 0 ;;
  catalog)
    [[ "$#" == 0 ]] || die 'Usage: php ext catalog'
    need_catalog
    jq -r '.extensions|to_entries|sort_by(.key)[]|
      "\(.key)\t\(.value.tier)\t\(.value.purpose)"' "$CATALOG"
    printf 'Built-in modules depend on how official PHP source was configured. Run php ext list VERSION.\n'
    exit 0 ;;
  list|status)
    [[ "$#" == 1 ]] || die 'Usage: php ext list VERSION'
    minor="$1"; php_paths
    printf 'PHP %s active modules:\n' "$minor"
    "$php" -m
    printf '\nIVPS-managed INI entries:\n'
    for ini in "$ini_dir"/20-ivps-*.ini; do
      [[ -f "$ini" && ! -L "$ini" ]] || continue
      grep -Fxq '; managed-by: iran-vps-packages php-ext' "$ini" || continue
      printf '%s\n' "$ini"
    done
    exit 0 ;;
  install|update|enable|disable) ;;
  *) usage; die 'Unknown operation' ;;
esac
[[ "$#" -ge 2 && "$#" -le 4 ]] || die 'Usage: php ext install|update|enable|disable NAME VERSION [OPTIONS]'
name="$1"; minor="$2"; shift 2
[[ "$name" =~ ^[a-z][a-z0-9_]{1,39}$ ]] || die 'Invalid extension name'
minor_ok "$minor" || die 'Invalid PHP minor'
restart=no; allow_dev=no
for opt in "$@"; do
  case "$opt" in
    --restart-fpm) restart=yes ;;
    --allow-dev) allow_dev=yes ;;
    *) die "Unrecognized option: $opt" ;;
  esac
done
[[ "$EUID" == 0 ]] || die 'Run with sudo'
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble &&
   "$(dpkg --print-architecture)" == amd64 ]] ||
  die 'Extension installer is currently verified only on Ubuntu 24.04 amd64'
for command_name in curl jq python3 tar sha256sum runuser flock apt-get; do
  command -v "$command_name" >/dev/null || die "Missing prerequisite: $command_name"
done
need_catalog; php_paths
metadata="$(jq -er --arg n "$name" '.extensions[$n] // empty' "$CATALOG")" ||
  die "Unlisted PHP extension $name; see ivps php ext catalog"
tier="$(jq -r '.tier' <<< "$metadata")"
[[ "$tier" != experimental ]] || die "Experimental module $name is gated until build tests pass"
[[ "$tier" != development || "$allow_dev" == yes || "$action" == disable ]] ||
  die "$name is a developer extension; explicitly pass --allow-dev to install or enable"
kind="$(jq -r '.kind' <<< "$metadata")"
[[ "$kind" == zend || "$kind" == extension ]] || die 'Invalid loader type'
loader=extension
[[ "$kind" != zend ]] || loader=zend_extension
ini="$ini_dir/20-ivps-$name.ini"
disabled="$base/current/etc/conf.d-disabled/20-ivps-$name.ini"
extroot="$base/pecl/$name"
current="$extroot/current"
is_owned(){
  [[ -f "$1" && ! -L "$1" ]] &&
    grep -Fxq '; managed-by: iran-vps-packages php-ext' "$1"
}
restart_fpm(){
  if [[ "$restart" == yes ]]; then
    if ! systemctl restart "ivps-php${minor/./}" ||
       ! systemctl is-active --quiet "ivps-php${minor/./}"; then
      # Preserve the last known working module/INI when an update fails.
      if [[ "$action" == install || "$action" == update ]]; then
        if [[ -n "${previous:-}" ]]; then
          ln -s "$previous" "$extroot/.fpm-rollback.$"
          mv -Tf "$extroot/.fpm-rollback.$" "$current"
        else
          rm -f -- "$current"
        fi
        if [[ "${hadini:-no}" == yes ]]; then
          printf '%s\n' "$oldini" > "$ini"
        else
          rm -f -- "$ini"
        fi
      elif [[ "$action" == disable && -f "$disabled" ]]; then
        mv -Tf "$disabled" "$ini"
      elif [[ "$action" == enable && -f "$ini" ]]; then
        mv -Tf "$ini" "$disabled"
      fi
      systemctl restart "ivps-php${minor/./}" || true
      die "PHP-FPM restart failed; IVPS restored the prior INI and module selection"
    fi
  else
    printf 'FPM not restarted; activate later: sudo systemctl restart ivps-php%s\n' "${minor/./}"
  fi
}
if [[ "$action" == enable || "$action" == disable ]]; then
  if [[ "$action" == disable ]]; then
    is_owned "$ini" || die 'No IVPS-managed enabled INI found'
    mkdir -p "$(dirname "$disabled")"
    [[ ! -e "$disabled" && ! -L "$disabled" ]] || die 'Disabled INI already exists'
    mv -T -- "$ini" "$disabled"
  else
    is_owned "$disabled" || die 'No disabled IVPS extension found'
    [[ ! -e "$ini" && ! -L "$ini" ]] || die 'INI entry already exists'
    mv -T -- "$disabled" "$ini"
    if ! "$php" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$name"; then
      mv -T -- "$ini" "$disabled"
      die 'Extension failed when re-enabled; restored disabled INI'
    fi
  fi
  printf '%s %s on PHP %s\n' "$action" "$name" "$minor"
  restart_fpm
  exit 0
fi
[[ -x "$phpconfig" && -x "$phpize" ]] ||
  die 'Official PHP installation lacks phpize and php-config'
[[ ! -L "$extroot" && ! -L "$extroot/releases" ]] ||
  die 'Unsafe extension storage symlink'
if [[ -e "$ini" || -L "$ini" ]]; then
  is_owned "$ini" || die "Refusing to overwrite unmanaged INI $ini"
fi
if [[ "$action" == update ]]; then
  is_owned "$ini" || die "IVPS has not installed $name; use install first"
fi
if "$php" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$name"; then
  is_owned "$ini" || die 'An unmanaged copy of the module is already loaded'
fi
while IFS= read -r dependency; do
  [[ -z "$dependency" ]] && continue
  "$php" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$dependency" ||
    die "Missing required PHP module: $dependency"
done < <(jq -r '.requires[]' <<< "$metadata")

exec 8>/var/lock/ivps-pecl-install.lock
flock -n 8 || die 'Another PECL operation is running'
work="$(mktemp -d)"
stage=''
cleanup(){
  local code=$?
  [[ -z "$stage" ]] || rm -rf -- "$stage"
  rm -rf -- "$work"
  return "$code"
}
trap cleanup EXIT
headers=(-H 'Accept: application/vnd.github+json')
if [[ -n "${GH_TOKEN:-}" ]]; then headers+=(-H "Authorization: Bearer $GH_TOKEN"); fi
: > "$work/tags"
for page in 1 2 3 4 5; do
  curl --proto '=https' --tlsv1.2 -fsS --retry 4 --connect-timeout 20 --max-time 120 \
    "${headers[@]}" \
    "https://api.github.com/repos/$REPO/releases?per_page=100&page=$page" \
    -o "$work/releases.json"
  jq -r --arg pre "pecl-$name-" \
    '.[]|select(.draft==false and .prerelease==false)|.tag_name|select(startswith($pre))' \
    "$work/releases.json" >> "$work/tags"
  [[ "$(jq length "$work/releases.json")" == 100 ]] || break
done
tag="$(grep -E "^pecl-$name-[0-9]+(\.[0-9]+){1,3}$" "$work/tags" | sort -V | tail -n 1 || true)"
[[ -n "$tag" ]] || die "No published stable PECL Release for $name; see GitHub Actions"
version="$(printf '%s' "$tag" | sed "s/^pecl-$name-//")"
filename="$name-$version.tgz"
curl --proto '=https' --tlsv1.2 -fsS --retry 4 --connect-timeout 20 --max-time 120 \
  "${headers[@]}" "https://api.github.com/repos/$REPO/releases/tags/$tag" \
  -o "$work/release.json"
jq -e --arg tag "$tag" --arg archive "$filename" \
  '.tag_name==$tag and .draft==false and .prerelease==false and
   ([.assets[].name]|sort)==(["manifest.json","SHA256SUMS",$archive]|sort)' \
  "$work/release.json" >/dev/null ||
  die 'Mirror release is incomplete or has unexpected assets'
for asset in "$filename" manifest.json SHA256SUMS; do
  url="$(jq -er --arg file "$asset" \
    '[.assets[]|select(.name==$file).browser_download_url]|
     if length==1 then .[0] else empty end' "$work/release.json")"
  [[ "$url" == "https://github.com/$REPO/releases/download/$tag/$asset" ]] ||
    die 'Unexpected GitHub release URL'
  curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fLSs \
    --retry 4 --connect-timeout 20 --max-time 300 "$url" -o "$work/$asset"
done
[[ "$(wc -l < "$work/SHA256SUMS")" == 2 ]] || die 'Unexpected checksum list length'
grep -Eq "^[a-f0-9]{64}  $filename$" "$work/SHA256SUMS" ||
  die 'Archive missing from checksum list'
grep -Eq '^[a-f0-9]{64}  manifest.json$' "$work/SHA256SUMS" ||
  die 'Manifest missing from checksum list'
(cd "$work" && sha256sum -c SHA256SUMS) || die 'SHA256 check failed'
jq -e --arg n "$name" --arg v "$version" --arg f "$filename" --arg tag "$tag" \
  '.schema==1 and .family=="pecl-source" and .name==$n and .version==$v
   and .filename==$f and .state=="stable" and .release_tag==$tag
   and .upstream_url==("https://pecl.php.net/get/"+$f)
   and (.source_sha256|test("^[a-f0-9]{64}$"))' \
  "$work/manifest.json" >/dev/null || die 'Invalid mirror manifest'
[[ "$(sha256sum "$work/$filename" | cut -d ' ' -f1)" == "$(jq -r '.source_sha256' "$work/manifest.json")" ]] ||
  die 'Tarball digest not recorded in manifest'
phpversion="$("$php" -r 'echo PHP_VERSION;')"
python3 - "$work/manifest.json" "$phpversion" <<'PY'
import json,sys
m=json.load(open(sys.argv[1]))
v=tuple(map(int,sys.argv[2].split('.')[:3]))
def norm(s):
    return tuple(map(int,(s.split('.')+['0','0'])[:3])) if s else None
if m.get('php_min') and v<norm(m['php_min']):
    sys.exit('Extension declares a higher minimum PHP version')
if m.get('php_max') and v>norm(m['php_max']):
    sys.exit('Extension declares a lower maximum PHP version')
PY
# Validate every archive member; refuse traversal and symlinks before extraction.
python3 - "$work/$filename" "$name" "$version" <<'PY'
import sys,tarfile,pathlib
path,name,ver=sys.argv[1:]
with tarfile.open(path,'r:gz') as f:
    items=f.getmembers()
    if len(items)>40000: sys.exit('Too many files in PECL source')
    for item in items:
        p=pathlib.PurePosixPath(item.name)
        if p.is_absolute() or '..' in p.parts or (
            not item.name.startswith(name+'-'+ver+'/') and item.name!='package.xml'
        ) or not (item.isfile() or item.isdir()):
            sys.exit('Unsafe member/link in PECL tarball')
    if not any(x.name==f'{name}-{ver}/config.m4' for x in items):
        sys.exit('Missing expected config.m4')
PY
if is_owned "$ini" && "$php" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$name"; then
  installed="$("$php" -r 'echo phpversion($argv[1]) ?: "";' "$name")"
  if [[ "$installed" == "$version" ]]; then
    echo "$name $version is already active on PHP $phpversion"
    exit 0
  fi
fi
mapfile -t libs < <(jq -r '.deps[]' <<< "$metadata")
deps=(build-essential autoconf automake libtool pkg-config ca-certificates)
deps+=("${libs[@]}")
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -s install --no-install-recommends -y "${deps[@]}" > "$work/apt-plan"
if grep '^Remv ' "$work/apt-plan"; then
  die 'APT would remove an installed package'
fi
apt-get install --no-install-recommends -y "${deps[@]}"
mkdir -p "$extroot/releases"
stage="$(mktemp -d "$extroot/releases/.stage.XXXXXXXX")"
mkdir -p "$work/src"
tar -xzf "$work/$filename" --no-same-owner -C "$work/src"
srcdir="$work/src/$name-$version"
[[ -f "$srcdir/config.m4" ]] || die 'Extracted source missing config.m4'
chmod 0755 "$work"
chown -R nobody:nogroup "$work/src"
jobs="$(nproc)"; (( jobs <= 4 )) || jobs=4
# The untrusted upstream configure/build scripts must never inherit root's
# GH_TOKEN, SSH_AUTH_SOCK, cloud credentials or other sensitive environment.
runuser -u nobody -- env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/tmp LANG=C LC_ALL=C bash -c '
 set -Eeuo pipefail
 cd "$1"
 "$2" >/dev/null
 ./configure --with-php-config="$3" >/dev/null
 make -j "$4" >/dev/null
' _ "$srcdir" "$phpize" "$phpconfig" "$jobs"
module="$srcdir/modules/$name.so"
[[ -s "$module" && ! -L "$module" ]] || die "Compiled module $name.so missing"
install -m 0644 "$module" "$stage/$name.so"
# mktemp creates a 0700 directory. PHP must traverse this release directory
# after it is moved under releases/, otherwise extension loading fails EACCES.
chmod 0755 "$stage"
"$php" -n -d "$loader=$stage/$name.so" -r \
  'exit(extension_loaded($argv[1]) ? 0 : 1);' "$name" ||
  die 'Compiled extension failed ABI/load test'
release="$extroot/releases/$version-php$phpversion"
[[ ! -e "$release" && ! -L "$release" ]] ||
  die 'Target extension release exists; refusing to overwrite it'
mv -- "$stage" "$release"
stage=''
[[ ! -e "$current" || -L "$current" ]] ||
  die 'Unmanaged extension current path exists'
previous="$(readlink "$current" 2>/dev/null || true)"
oldini=''
hadini=no
if is_owned "$ini"; then oldini="$(cat "$ini")"; hadini=yes; fi
mkdir -p "$ini_dir"
ln -s "$release" "$extroot/.current.$$"
mv -Tf "$extroot/.current.$$" "$current"
newini="$(mktemp "$ini_dir/.ivps-$name.XXXXXXXX")"
printf '; managed-by: iran-vps-packages php-ext\n; PECL %s %s for PHP %s\n%s=%s/%s.so\n' \
  "$name" "$version" "$phpversion" "$loader" "$current" "$name" > "$newini"
chmod 0644 "$newini"
mv -fT "$newini" "$ini"
if ! "$php" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$name"; then
  if [[ -n "$previous" ]]; then
    ln -s "$previous" "$extroot/.rollback.$$"
    mv -Tf "$extroot/.rollback.$$" "$current"
  else
    rm -f -- "$current"
  fi
  if [[ "$hadini" == yes ]]; then printf '%s\n' "$oldini" > "$ini"
  else rm -f -- "$ini"; fi
  die 'Extension activation failed; previous module restored'
fi
printf 'Installed PECL %s %s for IVPS PHP %s\n' "$name" "$version" "$phpversion"
printf 'Module: %s/%s.so\nINI: %s\n' "$current" "$name" "$ini"
restart_fpm
