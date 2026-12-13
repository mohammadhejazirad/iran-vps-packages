#!/usr/bin/env bash
# Install a release-pinned, checksum-verified Composer PHAR from this mirror.
# The upstream PHAR is verified against getcomposer.org SHA-256 and the official
# composer/composer GitHub attestation *by the publishing workflow*.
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
COMPOSER_CHANNEL="${COMPOSER_CHANNEL:-stable}"
COMPOSER_VERSION="${COMPOSER_VERSION:-}"
[[ "$COMPOSER_CHANNEL" == stable || "$COMPOSER_CHANNEL" == lts ]] || {
  echo "COMPOSER_CHANNEL must be stable or lts" >&2; exit 2;
}
[[ -z "$COMPOSER_VERSION" || "$COMPOSER_VERSION" =~ ^2\.[0-9]+\.[0-9]+$ ]] || {
  echo "COMPOSER_VERSION must be a stable 2.x.y version" >&2; exit 2;
}
if [[ "$COMPOSER_CHANNEL" == lts && -n "$COMPOSER_VERSION" ]]; then
  [[ "$COMPOSER_VERSION" =~ ^2\.2\.[0-9]+$ ]] || {
    echo "Only Composer 2.2.x belongs to the LTS channel" >&2; exit 2;
  }
fi
[[ "$EUID" -eq 0 ]] || { echo "Run using sudo/root" >&2; exit 2; }
[[ -r /etc/os-release ]] || { echo "Unsupported operating system" >&2; exit 2; }
. /etc/os-release
[[ "$ID" == ubuntu && "$VERSION_CODENAME" == noble ]] || {
  echo "Only Ubuntu Server 24.04 (noble) is supported" >&2; exit 2;
}
for cmd in jq sha256sum flock awk grep mktemp; do
  command -v "$cmd" >/dev/null || { echo "Required tool missing: $cmd" >&2; exit 2; }
done
php_bin="${COMPOSER_PHP_BIN:-}"
if [[ -z "$php_bin" ]]; then
  for candidate in /opt/iran-vps/php/8.5/current/bin/php \
                   /opt/iran-vps/php/8.4/current/bin/php \
                   /opt/iran-vps/php/8.3/current/bin/php; do
    if [[ -x "$candidate" ]]; then php_bin="$candidate"; break; fi
  done
  if [[ -z "$php_bin" ]]; then php_bin="$(command -v php || true)"; fi
fi
[[ "$php_bin" == /* && -x "$php_bin" ]] || {
  echo "No usable PHP CLI. Install PHP first or set COMPOSER_PHP_BIN to an absolute executable PHP path." >&2; exit 2;
}
php_id="$("$php_bin" -r 'echo PHP_VERSION_ID;' 2>/dev/null)"
[[ "$php_id" =~ ^[0-9]+$ ]] || { echo "PHP CLI is not usable" >&2; exit 1; }
if [[ "$COMPOSER_CHANNEL" == stable ]]; then
  (( php_id >= 70205 )) || { echo "Composer stable requires PHP 7.2.5+" >&2; exit 1; }
else
  (( php_id >= 50300 )) || { echo "Composer 2.2 LTS requires PHP 5.3+" >&2; exit 1; }
fi

exec 9>/var/lock/ivps-composer-install.lock
flock -n 9 || { echo "Another Composer installation is in progress" >&2; exit 1; }

work="$(mktemp -d)"
stage=""
cleanup() {
  result=$?
  [[ -z "$stage" ]] || rm -rf -- "$stage"
  rm -rf -- "$work"
  return "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# An API token is OPTIONAL on a server. It is used only for the GitHub API,
# never in a download URL and never forwarded to release asset CDN redirects.
api_headers=(-H 'Accept: application/vnd.github+json')
if [[ -n "${GH_TOKEN:-}" ]]; then
  api_headers+=(-H "Authorization: Bearer $GH_TOKEN")
fi
api="https://api.github.com/repos/$REPO/releases"
api_get() {
  curl --proto '=https' --tlsv1.2 -fsS --retry 4 --connect-timeout 20 --max-time 120 \
    "${api_headers[@]}" "$1"
}
if [[ -n "$bundle" ]]; then
  copy_asset manifest.json
  bundled_version="$(jq -er '.version | strings' "$work/manifest.json")"
  [[ -z "$COMPOSER_VERSION" || "$COMPOSER_VERSION" == "$bundled_version" ]] || exit 1
  COMPOSER_VERSION="$bundled_version"
elif [[ -z "$COMPOSER_VERSION" ]]; then
  releases="$(api_get "$api?per_page=100")"
  COMPOSER_VERSION="$(jq -er --arg channel "$COMPOSER_CHANNEL" '
    [.[] | select(.draft == false and .prerelease == false)
      | .tag_name | select(test("^composer-" + $channel + "-2[.][0-9]+[.][0-9]+$"))
      | sub("^composer-" + $channel + "-"; "") | split(".") | map(tonumber)]
    | sort | last | if . == null then empty else join(".") end
  ' <<<"$releases")" || { echo "No published Composer $COMPOSER_CHANNEL PHAR release found" >&2; exit 1; }
fi
[[ "$COMPOSER_VERSION" =~ ^2\.[0-9]+\.[0-9]+$ ]] || exit 1
[[ "$COMPOSER_CHANNEL" != lts || "$COMPOSER_VERSION" =~ ^2\.2\.[0-9]+$ ]] || exit 1
tag="composer-$COMPOSER_CHANNEL-$COMPOSER_VERSION"
if [[ -z "$bundle" ]]; then
  release="$(api_get "$api/tags/$tag")"
  jq -e --arg tag "$tag" '
    .tag_name==$tag and .draft==false and .prerelease==false
    and ([.assets[].name]|sort == ["SHA256SUMS","UPSTREAM-SHA256SUM","composer.phar","composer.phar.asc","manifest.json"])
  ' <<<"$release" >/dev/null || { echo "Incomplete or unexpected Composer release asset set" >&2; exit 1; }
fi
asset_download() {
  local asset="$1" url
  if [[ -n "$bundle" ]]; then copy_asset "$asset"; return; fi
  url="$(jq -er --arg name "$asset" \
    '[.assets[] | select(.name == $name) | .browser_download_url] |
     if length == 1 then .[0] else empty end' <<<"$release")"
  [[ "$url" == "https://github.com/$REPO/releases/download/$tag/$asset" ]] || {
    echo "Unexpected Composer mirror asset URL: $url" >&2; exit 1;
  }
  curl --proto '=https' --proto-redir '=https' --tlsv1.2 \
    --fail --silent --show-error --location --max-redirs 6 \
    --retry 4 --connect-timeout 20 --max-time 600 \
    "$url" -o "$work/$asset"
  [[ -s "$work/$asset" ]] || { echo "Empty Composer Release asset: $asset" >&2; exit 1; }
}
for asset in composer.phar composer.phar.asc UPSTREAM-SHA256SUM SHA256SUMS manifest.json; do
  asset_download "$asset"
done

verify_hash_list composer.phar composer.phar.asc UPSTREAM-SHA256SUM
jq -e --arg channel "$COMPOSER_CHANNEL" --arg version "$COMPOSER_VERSION" \
  --arg tag "$tag" '
    .schema == 1 and .product == "composer"
    and .channel == $channel and .version == $version and .release_tag == $tag
    and .upstream.url == ("https://getcomposer.org/download/" + $version + "/composer.phar")
    and .upstream.sha256_url == (.upstream.url + ".sha256sum")
    and .upstream.signature_url == (.upstream.url + ".asc")
    and (.upstream.sha256 | test("^[a-f0-9]{64}$"))
    and .attestation.verified == true and .attestation.repository == "composer/composer"
  ' "$work/manifest.json" >/dev/null || {
  echo "Untrusted Composer Release provenance metadata" >&2; exit 1;
}
expected="$(jq -r '.upstream.sha256' "$work/manifest.json")"
[[ "$(wc -l < "$work/UPSTREAM-SHA256SUM")" == 1 ]] || {
  echo "Unexpected format in upstream Composer checksum list" >&2; exit 1;
}
read -r official upstream_file < "$work/UPSTREAM-SHA256SUM"
[[ "$upstream_file" == composer.phar || "$upstream_file" == '*composer.phar' ]] || {
  echo "Unexpected upstream Composer filename in checksum list" >&2; exit 1;
}
actual="$(sha256sum "$work/composer.phar" | awk '{print $1}')"
[[ "$official" =~ ^[a-f0-9]{64}$ && "$actual" == "$expected" && "$actual" == "$official" ]] || {
  echo "Composer PHAR upstream checksum verification failed" >&2; exit 1;
}
"$php_bin" "$work/composer.phar" --no-ansi --version > "$work/composer-version.txt"
grep -Fq "Composer version $COMPOSER_VERSION " "$work/composer-version.txt" || {
  echo "Verified Composer PHAR cannot run on selected PHP" >&2; exit 1;
}

base="/opt/iran-vps/composer"
target="$base/releases/$COMPOSER_CHANNEL-$COMPOSER_VERSION"
mkdir -p "$base/releases"
if [[ -e "$target" || -L "$target" ]]; then
  [[ -f "$target/composer.phar" && ! -L "$target" && ! -L "$target/composer.phar" ]] || {
    echo "Existing Composer target is invalid" >&2; exit 1;
  }
  [[ "$(sha256sum "$target/composer.phar" | awk '{print $1}')" == "$expected" ]] || {
    echo "Installed Composer target differs from verified release; refusing overwrite" >&2; exit 1;
  }
else
  stage="$(mktemp -d "$base/releases/.staging.XXXXXXXX")"
  install -m 0644 "$work/composer.phar" "$stage/composer.phar"
  install -m 0644 "$work/manifest.json" "$stage/manifest.json"
  install -m 0644 "$work/SHA256SUMS" "$stage/SHA256SUMS"
  install -m 0644 "$work/UPSTREAM-SHA256SUM" "$stage/UPSTREAM-SHA256SUM"
  # mktemp creates mode 0700; installed Composer must be readable by the
  # unprivileged project/deployment user, not just root.
  chmod 0755 "$stage"
  mv -- "$stage" "$target"
  stage=""
fi

# Never overwrite an unmanaged Composer command. Updates installed by this
# project use the same marker and an atomic replacement of the wrapper.
wrapper='/usr/local/bin/composer'
if [[ -e "$wrapper" || -L "$wrapper" ]]; then
  [[ -f "$wrapper" && ! -L "$wrapper" ]] &&
    grep -Fxq '# managed-by: iran-vps-packages composer' "$wrapper" || {
    echo "Existing $wrapper is not managed by this project; refusing to replace" >&2
    exit 1
  }
fi
launcher="$(mktemp /usr/local/bin/.ivps-composer.XXXXXXXX)"
cat > "$launcher" <<EOF
#!/usr/bin/env bash
# managed-by: iran-vps-packages composer
EOF
printf 'exec %q %q "$@"\n' "$php_bin" "$base/current/composer.phar" >> "$launcher"
chmod 0755 "$launcher"
# Switch active release only after its archive has passed every check.
old=""
[[ ! -L "$base/current" ]] || old="$(readlink "$base/current")"
[[ ! -e "$base/current" || -L "$base/current" ]] || {
  rm -f -- "$launcher"
  echo "Unmanaged current Composer path; refusing to replace" >&2; exit 1;
}
new_link="$base/.current.$$"
ln -s "$target" "$new_link"
mv -Tf "$new_link" "$base/current"
if ! mv -f -- "$launcher" "$wrapper"; then
  if [[ -n "$old" ]]; then
    ln -s "$old" "$base/.restore.$$"
    mv -Tf "$base/.restore.$$" "$base/current"
  else
    rm -f "$base/current"
  fi
  exit 1
fi
"$wrapper" --no-ansi --version
echo "Composer $COMPOSER_VERSION ($COMPOSER_CHANNEL) installed from verified mirror."
echo "Active PHAR: $base/current/composer.phar"
echo "Launcher: $wrapper; PHP: $php_bin"
echo "Composer package installations still use Packagist and their configured package repositories."
