#!/usr/bin/env bash
# Mirror Composer's official PHAR, never its upstream installer script.
# Trust roots: HTTPS getcomposer.org SHA-256 + official composer/composer attestation.
set -Eeuo pipefail
umask 077

COMPOSER_CHANNEL="${COMPOSER_CHANNEL:-stable}"
OUT_DIR="${OUT_DIR:-$PWD/dist/composer}"
[[ "$COMPOSER_CHANNEL" == stable || "$COMPOSER_CHANNEL" == lts ]] || {
  echo "COMPOSER_CHANNEL must be stable or lts." >&2; exit 2;
}
[[ "${GH_REPO:-}" == "mohammadhejazirad/iran-vps-packages" ]] || {
  echo "Set GH_REPO to the authorized public mirror repository." >&2; exit 2;
}
for program in curl jq gh sha256sum php grep; do
  command -v "$program" >/dev/null || { echo "Missing tool: $program" >&2; exit 2; }
done

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

# Download only from HTTPS getcomposer.org, with no silent CDN or mirror fallback.
official_download() {
  local url="$1" output="$2" effective
  [[ "$url" == https://getcomposer.org/* ]] || {
    echo "Unexpected Composer upstream: $url" >&2; exit 1;
  }
  echo "Fetching official Composer upstream: $url" >&2
  effective="$(curl --proto '=https' --proto-redir '=https' --tlsv1.2 \
    --compressed --fail --silent --show-error --location --max-redirs 3 \
    --retry 4 --connect-timeout 20 --max-time 360 \
    --output "$output" --write-out '%{url_effective}' "$url")"
  # Composer.org officially redirects versioned .asc signature files to a
  # GitHub Release asset. Restrict this exception to .asc AND the exact
  # release-assets.githubusercontent.com host, never to arbitrary mirrors.
  case "$effective" in
    https://getcomposer.org/*) ;;
    https://release-assets.githubusercontent.com/*)
      [[ "$url" == https://getcomposer.org/download/*.asc ]] || {
        echo "Non-signature Composer redirect to GitHub assets blocked" >&2; exit 1;
      }
      ;;
    *)
      host="${effective#https://}"
      host="${host%%/*}"
      echo "Unexpected Composer upstream redirect host blocked: $host" >&2
      exit 1 ;;
  esac
  [[ -s "$output" ]] || { echo "Empty upstream asset: $url" >&2; exit 1; }
}

official_download "https://getcomposer.org/versions" "$work/versions.json"
case "$COMPOSER_CHANNEL" in
  stable)
    entry="$(jq -cer '[.stable[]? | select(.lts == false and (.version | type == "string"))]
       | if length > 0 then .[0] else empty end' "$work/versions.json")" || exit 1 ;;
  lts)
    entry="$(jq -cer '.[ "2.2" ] | if type == "array" and length > 0 then .[0] else empty end' \
       "$work/versions.json")" || exit 1 ;;
esac
version="$(jq -er '.version' <<<"$entry")"
[[ "$version" =~ ^2\.[0-9]+\.[0-9]+$ ]] || {
  echo "Unexpected Composer version: $version" >&2; exit 1;
}
if [[ "$COMPOSER_CHANNEL" == lts ]]; then
  [[ "$version" =~ ^2\.2\.[0-9]+$ ]] || { echo "Invalid LTS version" >&2; exit 1; }
  [[ "$(jq -r '.lts' <<<"$entry")" == true ]] || {
    echo "Composer LTS metadata not marked LTS" >&2; exit 1;
  }
fi
[[ "$(jq -r '.path' <<<"$entry")" == "/download/$version/composer.phar" ]] || {
  echo "Composer version path does not match official API" >&2; exit 1;
}
url="https://getcomposer.org/download/$version/composer.phar"
official_download "$url" "$work/composer.phar"
official_download "$url.sha256sum" "$work/UPSTREAM-SHA256SUM"
official_download "$url.asc" "$work/composer.phar.asc"

# The upstream SHA-256 comes directly from Composer's official site,
# independently of any checksum later published by this mirror.
# Version-pinned releases expose composer.phar.sha256sum (HASH  filename).
# Never treat a download page, error response or additional checksum lines as trusted.
[[ "$(wc -l < "$work/UPSTREAM-SHA256SUM")" == 1 ]] || {
  echo "Unexpected format in upstream Composer SHA-256 sum file" >&2; exit 1;
}
read -r expected sum_file < "$work/UPSTREAM-SHA256SUM"
[[ "$sum_file" == "composer.phar" || "$sum_file" == "*composer.phar" ]] || {
  echo "Unexpected Composer upstream SHA256SUM filename: $sum_file" >&2; exit 1;
}
[[ "$expected" =~ ^[a-f0-9]{64}$ ]] || {
  echo "Invalid official Composer SHA-256" >&2; exit 1;
}
actual="$(sha256sum "$work/composer.phar" | cut -d' ' -f1)"
[[ "$actual" == "$expected" ]] || {
  echo "Composer PHAR does not match getcomposer.org's SHA-256." >&2; exit 1;
}

# Composer officially documents this GitHub artifact attestation:
# https://getcomposer.org/doc/faqs/how-to-install-composer-programmatically.md
# This check is independent of the mirror account and cannot be bypassed.
gh attestation verify "$work/composer.phar" --repo composer/composer \
  --format json > "$work/composer-attestation-result.json"
[[ -s "$work/composer-attestation-result.json" ]] || {
  echo "Missing official Composer attestation verification result." >&2; exit 1;
}

# Smoke-test the actual verified PHAR before making it available to users.
php "$work/composer.phar" --no-ansi --version > "$work/version.txt"
grep -Fq "Composer version $version " "$work/version.txt" || {
  cat "$work/version.txt" >&2
  echo "Composer PHAR version mismatch." >&2; exit 1;
}

cp "$work/composer.phar" "$work/composer.phar.asc" "$work/UPSTREAM-SHA256SUM" "$OUT_DIR/"
(
  cd "$OUT_DIR"
  sha256sum composer.phar composer.phar.asc UPSTREAM-SHA256SUM > SHA256SUMS
  sha256sum -c SHA256SUMS
)
tag="composer-$COMPOSER_CHANNEL-$version"
jq -n --arg channel "$COMPOSER_CHANNEL" --arg version "$version" \
  --arg tag "$tag" --arg upstream "$url" --arg sha256 "$expected" \
  '{
    schema: 1, product: "composer", channel: $channel, version: $version,
    release_tag: $tag,
    upstream: { url: $upstream, sha256_url: ($upstream + ".sha256sum"),
      signature_url: ($upstream + ".asc"), sha256: $sha256 },
    attestation: { repository: "composer/composer", verified: true },
    installer_warning: "Composer does not recommend redistributing its upstream installer; this release contains the original PHAR only."
  }' > "$OUT_DIR/manifest.json"

echo "Official Composer $version ($COMPOSER_CHANNEL) verified: SHA-256 and composer/composer attestation."
