#!/usr/bin/env bash
# Publish PHP source archives obtained exclusively from PHP.net.
# Verify both official SHA-256 metadata and a pinned release-manager GPG signature.
set -Eeuo pipefail

PHP_MINOR="${PHP_MINOR:-8.3}"
OUT_DIR="${OUT_DIR:-$PWD/dist/php-source}"
[[ "$PHP_MINOR" =~ ^8\.(3|4|5)$ ]] || { echo "Supported PHP branches: 8.3, 8.4, 8.5" >&2; exit 2; }
for cmd in curl jq sha256sum gpg tar awk; do
  command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 2; }
done
[[ -n "${GH_REPO:-}" ]] || { echo "GH_REPO is required" >&2; exit 2; }
[[ "$GH_REPO" == "mohammadhejazirad/iran-vps-packages" ]] || exit 2

# Official release-manager fingerprints from https://www.php.net/gpg-keys.php.
# Keys can be TRANSPORTED by a keyserver; identities are not trusted until their
# primary fingerprints have been checked against these pinned values.
case "$PHP_MINOR" in
  8.3)
    approved=(1198C0117593497A5EC5C199286AF1F9897469DC AFD8691FDAEDF03BDF6E460563F15A9B715376CA C28D937575603EB4ABB725861C0779DC5C0A9DE4)
    ;;
  8.4)
    approved=(AFD8691FDAEDF03BDF6E460563F15A9B715376CA 9D7F99A0CB8F05C8A6958D6256A97AF7600A39A6 0616E93D95AF471243E26761770426E17EBBB3DD)
    ;;
  8.5)
    approved=(1198C0117593497A5EC5C199286AF1F9897469DC 49D9AF6BC72A80D6691719C8AA23F5BE9C7097D4 D95C03BC702BE9515344AE3374E44BC9067701A5)
    ;;
esac

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd -P)"
WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT
mkdir -m 0700 "$WORK/gnupg"
chmod 0700 "$WORK/gnupg"
curl_php() {
  local url="$1" target="$2" actual
  actual="$(curl --proto '=https' --proto-redir '=https' --tlsv1.2 \
    --fail --silent --show-error --location --max-redirs 4 \
    --retry 4 --connect-timeout 20 --max-time 300 \
    --output "$target" --write-out '%{url_effective}' "$url")"
  case "$actual" in
    https://www.php.net/*|https://php.net/*|https://downloads.php.net/*) ;;
    *) echo "Non-official PHP download redirect blocked: $actual" >&2; exit 1 ;;
  esac
}

# The official PHP release API identifies the latest patch for each requested minor.
curl_php "https://www.php.net/releases/index.php?json&version=$PHP_MINOR" "$WORK/release.json"
version="$(jq -er '.version' "$WORK/release.json")"
[[ "$version" =~ ^8\.(3|4|5)\.[0-9]+$ && "$version" == "$PHP_MINOR".* ]] || {
  echo "Official API returned a version outside $PHP_MINOR: $version" >&2; exit 1;
}
file="php-$version.tar.xz"
hash="$(jq -er --arg file "$file" '[.source[] | select(.filename == $file) | .sha256] | if length == 1 then .[0] else empty end' "$WORK/release.json")"
[[ "$hash" =~ ^[a-f0-9]{64}$ ]] || { echo "Official PHP SHA-256 missing" >&2; exit 1; }
url="https://www.php.net/distributions/$file"
curl_php "$url" "$WORK/$file"
curl_php "$url.asc" "$WORK/$file.asc"
[[ "$(sha256sum "$WORK/$file" | cut -d' ' -f1)" == "$hash" ]] || {
  echo "PHP.net source checksum mismatch" >&2; exit 1;
}
tar -tJf "$WORK/$file" >/dev/null

# Retrieve public keys from keyservers only, NEVER source tarballs or binaries.
# Keyserver contents cannot change the pinned trust anchors.
available=0
for fp in "${approved[@]}"; do
  keyfile="$WORK/key-$fp.asc"
  if ! curl --proto '=https' --proto-redir '=https' --tlsv1.2 \
      --fail --silent --show-error --location --retry 2 \
      --connect-timeout 10 --max-time 35 \
      "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$fp" \
      -o "$keyfile"; then
    if ! curl --proto '=https' --proto-redir '=https' --tlsv1.2 \
        --fail --silent --show-error --location --retry 2 \
        --connect-timeout 10 --max-time 35 \
        "https://keys.openpgp.org/vks/v1/by-fingerprint/$fp" \
        -o "$keyfile"; then
      echo "Key transport unavailable for $fp" >&2
      continue
    fi
  fi
  primary="$(gpg --batch --show-keys --with-colons "$keyfile" 2>/dev/null | awk -F: '$1=="fpr"{print $10;exit}')"
  if [[ "$primary" != "$fp" ]]; then
    echo "Rejecting key with wrong fingerprint for $fp" >&2
    continue
  fi
  gpg --batch --homedir "$WORK/gnupg" --import "$keyfile" >/dev/null 2>&1
  available=$(( available + 1 ))
done
(( available > 0 )) || { echo "No PHP release-manager public keys imported" >&2; exit 1; }
gpg --batch --homedir "$WORK/gnupg" --status-fd 1 \
  --verify "$WORK/$file.asc" "$WORK/$file" >"$WORK/gpg-status.txt" 2>"$WORK/gpg-errors.txt" || {
  cat "$WORK/gpg-errors.txt" >&2
  echo "PHP source signature is invalid/unverifiable" >&2
  exit 1
}
signer="$(awk '/^\[GNUPG:\] VALIDSIG / {print $3;exit}' "$WORK/gpg-status.txt")"
primary="$(awk '/^\[GNUPG:\] VALIDSIG / {print $NF;exit}' "$WORK/gpg-status.txt")"
[[ "$primary" =~ ^[A-F0-9]{40}$ ]] || primary="$signer"
approved_signer=0
for fp in "${approved[@]}"; do
  if [[ "$primary" == "$fp" ]]; then approved_signer=1; break; fi
done
(( approved_signer == 1 )) || { echo "PHP release signature not from approved branch manager" >&2; exit 1; }
gpg --batch --homedir "$WORK/gnupg" --armor --export "$primary" > "$WORK/php-release-signer.asc"
[[ -s "$WORK/php-release-signer.asc" ]] || exit 1

cp "$WORK/$file" "$WORK/$file.asc" "$WORK/php-release-signer.asc" "$OUT_DIR/"
(
  cd "$OUT_DIR"
  sha256sum "$file" "$file.asc" php-release-signer.asc > SHA256SUMS
  sha256sum -c SHA256SUMS
)
tag="php-src-$version"
jq -n --arg version "$version" --arg minor "$PHP_MINOR" --arg source_url "$url" \
  --arg source_sha256 "$hash" --arg signer_fingerprint "$primary" --arg tag "$tag" \
  --arg source_file "$file" \
  '{schema:2,family:"php",distribution:"official-php-net-source",version:$version,minor:$minor,
    release_tag:$tag,source_url:$source_url,signature_url:($source_url+".asc"),
    source_sha256:$source_sha256,signer_fingerprint:$signer_fingerprint,
    official_metadata_url:("https://www.php.net/releases/index.php?json&version="+$minor),
    source_file:$source_file,
    notice:"Source published by PHP.net; this project is NOT an official PHP binary packager."}' \
  > "$OUT_DIR/manifest.json"
printf 'VERIFIED_PHP_VERSION=%s\n' "$version" >> "${GITHUB_ENV:-/dev/null}"
printf 'Verified PHP.net source and upstream GPG signature: %s %s\n' "$version" "$primary"
