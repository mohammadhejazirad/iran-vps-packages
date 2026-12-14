#!/usr/bin/env bash
# CI-only disposable Ubuntu 24.04 package build for a stable PECL release.
# Never runs phpize on the user's production host.
set -Eeuo pipefail
[[ "$#" == 2 || "$#" == 3 ]] || { echo 'Usage: smoke-pecl-source.sh NAME BUNDLE_DIR [IVPS_PHP_BIN]' >&2; exit 2; }
name="$1"
bundle="$2"
[[ "$name" =~ ^[a-z][a-z0-9_]{1,39}$ ]] || exit 2
[[ -d "$bundle" && -r "$bundle/manifest.json" ]] || exit 2
repo="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"
jq -e --arg n "$name" '.name==$n and .family=="pecl-source" and .state=="stable"' "$bundle/manifest.json" >/dev/null
filename="$(jq -er '.filename' "$bundle/manifest.json")"
version="$(jq -er '.version' "$bundle/manifest.json")"
[[ "$filename" == "$name-$version.tgz" ]] || exit 2
[[ -f "$bundle/$filename" ]] || exit 2
(cd "$bundle" && sha256sum -c SHA256SUMS)
if [[ "$#" == 3 ]]; then
  php_bin="$3"
  phpize_bin="$(dirname "$php_bin")/phpize"
  config_bin="$(dirname "$php_bin")/php-config"
  [[ -x "$php_bin" && -x "$phpize_bin" && -x "$config_bin" ]] ||
    { echo 'IVPS PHP does not provide phpize/php-config' >&2; exit 1; }
  deps=(build-essential autoconf automake libtool pkg-config)
else
  php_bin="$(command -v php8.3 || true)"
  phpize_bin="$(command -v phpize8.3 || true)"
  config_bin="$(command -v php-config8.3 || true)"
  deps=(build-essential autoconf automake libtool pkg-config php8.3-dev php8.3-cli)
fi
mapfile -t libs < <(jq -r --arg n "$name" '.extensions[$n].deps[]' "$repo/data/php-extensions.json")
deps+=("${libs[@]}")
sudo apt-get -o Acquire::Retries=3 update -qq
sudo apt-get install -y --no-install-recommends "${deps[@]}"
if [[ "$#" == 2 ]]; then
  php_bin="$(command -v php8.3)"
  phpize_bin="$(command -v phpize8.3)"
  config_bin="$(command -v php-config8.3)"
fi
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
tar -xzf "$bundle/$filename" --no-same-owner -C "$work"
source_dir="$work/$name-$version"
[[ -s "$source_dir/config.m4" ]] || exit 1
(
 cd "$source_dir"
 "$phpize_bin" > "$work/phpize.log"
 ./configure --with-php-config="$config_bin" > "$work/configure.log"
 make -j 2 > "$work/make.log"
)
so="$source_dir/modules/$name.so"
[[ -s "$so" ]] || { tail -n 120 "$work/make.log" >&2; exit 1; }
kind="$(jq -er --arg n "$name" '.extensions[$n].kind' "$repo/data/php-extensions.json")"
loader=extension
[[ "$kind" != zend ]] || loader=zend_extension
args=(-n)
if [[ "$name" == mailparse ]]; then
  args+=(-d extension=mbstring)
fi
args+=(-d "$loader=$so")
"$php_bin" "${args[@]}" -r 'exit(extension_loaded($argv[1]) ? 0 : 1);' "$name"
printf 'PECL %s %s source successfully compiled and loaded with %s.\n' "$name" "$version" "$("$php_bin" -r 'echo PHP_VERSION;')"
