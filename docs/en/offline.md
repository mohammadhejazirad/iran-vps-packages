# Install from a local bundle on a restricted network

A successful GitHub page load or Speedtest does not prove the Release CDN works. Run the read-only diagnostic using an actual release download URL:

    bash scripts/doctor.sh --asset 'HTTPS_ASSET_URL'

Use a small manifest to isolate routing failure, then repeat with a representative payload.

1. Use the installer from a full, reviewed commit SHA, not a mutable branch.
2. Select a single tag from [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases). On the connected machine, run:

       gh release download "$TAG" --repo mohammadhejazirad/iran-vps-packages --dir "$BUNDLE"

   Download all assets, including manifest.json and SHA256SUMS. Keep Docker, PHP and Composer releases in separate directories.
3. Run sha256sum --strict -c SHA256SUMS inside the bundle. This is a transfer check, not independent provenance. On the connected machine, compare Docker's five package digests with vendor-signed APT metadata; compare PHP with the PHP.net signed release; verify Composer with gh attestation verify composer.phar --repo composer/composer or compare its digest with Composer.org independently. Retain the output of sha256sum SHA256SUMS over a trusted channel separate from the bundle if you want to require it on the VPS.
4. Copy the completed bundle and reviewed script by SSH to a private directory on the VPS. Verify the SSH host key as usual.

## Install on Ubuntu 24.04

    sudo IVPS_SHA256SUMS_DIGEST=YOUR_VERIFIED_64_HEX bash ./docker.sh --from-dir /path/to/docker-bundle
    sudo PHP_MINOR=8.4 IVPS_SHA256SUMS_DIGEST=YOUR_VERIFIED_64_HEX bash ./php.sh --from-dir /path/to/php-bundle
    sudo COMPOSER_CHANNEL=stable IVPS_SHA256SUMS_DIGEST=YOUR_VERIFIED_64_HEX bash ./composer.sh --from-dir /path/to/composer-bundle

Set the PHP minor or Composer channel to match the manifest. The PHP installer independently re-verifies the PHP.net signature. Docker and Composer checksum lists are not independent signatures. Local mode contacts no GitHub API or Release CDN; Docker and PHP may still contact Ubuntu APT for dependencies. A fully air-gapped install needs a separately prepared and verified dependency closure. Composer project dependencies and Docker images are separate resources.
