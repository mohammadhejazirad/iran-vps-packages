# Security Policy | سیاست امنیتی

## Reporting a vulnerability

Please avoid publishing a working exploit in a public issue. Use GitHub's **Report a vulnerability / private vulnerability reporting** feature if enabled for this repository. Otherwise, contact the maintainer privately through their GitHub profile and request a secure reporting channel before sharing sensitive details. **Never include tokens, private keys, IP addresses, or server credentials in public issues.**

## Trust model

1. Docker is acquired from Docker's official signed APT repository with a pinned key fingerprint. PHP 8.3/8.4/8.5 **source** is acquired only from `www.php.net` / `downloads.php.net`, with official PHP.net release API SHA-256 and a detached GPG signature verified against branch-specific pinned release-manager fingerprints. The PHP public keyring comes from `www.php.net/distributions/php-keyring.gpg`.
2. Docker `.deb` files are checked against signed APT metadata. PHP source tarballs are not built by third-party APT repositories; PHP.net source archives, signatures, signer keys and manifests are published **unmodified** in versioned `php-src-*` GitHub Releases. Compilers and ordinary C library dependencies still come from the host's Ubuntu repositories.
3. Docker installer checks Release metadata, SHA-256, package names, architecture, and APT simulation. PHP installer independently checks signed PHP.net source (archive SHA-256 and release-manager signature), builds into isolated version-specific prefixes under `/opt/iran-vps/php/8.x`, and starts a version-specific Unix-socket PHP-FPM service without changing `/usr/bin/php`.
4. **The Release SHA256SUMS is not an independent signature**: if the GitHub maintainer account is compromised, both binaries and checksums could be modified. Production deployment needs additional independent provenance/signing and pinned release digests.
5. No `curl | sudo bash`, `trusted=yes`, `--allow-unauthenticated`, unchecked custom PPA, weak TLS mode, secret commits, or automatically exposed database ports.
6. GitHub Actions use minimal `contents: read` for CI and `contents: write` for releases, no external PR secrets, and pinned first-party checkout SHA.
7. Existing package conflicts are not silently removed. Root install scripts should be inspected and pinned to reviewed Git commit revisions.

## Composer trust chain

Composer's **unmodified PHAR** is downloaded by a write-scoped GitHub Actions publisher from `https://getcomposer.org/download/<version>/composer.phar` only. It is checked against the exact upstream `.sha256` published by `getcomposer.org` and independently verified using `gh attestation verify --repo composer/composer`. Its detached `.asc` is preserved, but is not claimed to be validated by the mirror's server-side installer. The upstream Composer installer script is **not** redistributed, as instructed by Composer.

The VPS installer downloads the PHAR and manifest from a version-pinned public mirror Release, checks SHA-256 and official digest consistency, and refuses to replace an unmanaged existing `/usr/local/bin/composer`. SHA-256 from the same GitHub account is **not an independent trust root**; users requiring a stronger guarantee should verify the upstream attestation independently or pin a trusted digest. `composer install` still connects to Packagist and configured dependency repositories: this mirror is only for the Composer executable.

## Limitations

- Supported host target: Ubuntu 24.04 amd64 for Docker and official PHP source builds; PHP on-host compilation remains beta pending complete clean-host smoke checks. Other distributions/architectures must not be assumed supported.
- Standard Ubuntu build-time dependencies are NOT mirrored. Internet/CDN access and normal Ubuntu mirrors are still required. Public GitHub Release asset hashes alone are not an independent vendor trust root; PHP's official GPG signature supplies upstream authenticity.
- Scheduled GitHub Actions are best-effort and can be delayed. Monitor Release and CI status.
- Database administration, hardening, backups, TLS, and host firewall changes are outside initial bootstrap scripts. Protect network services before use.
- Third-party licenses and their redistribution terms require ongoing review; a package being publicly downloadable does not automatically confer mirror rights.
- Release retention and GitHub's platform rules still apply.

## Legacy PHP package warning

Releases with names `php84-noble-*` and `php85-noble-*` were built earlier using signed Sury packaging. They are historical third-party binary artifacts, **not PHP.net official releases**, and the active PHP source installer will never use them. Only new `php-src-8.x.y` artifacts come from upstream PHP.net. Maintain separate trust policies for any legacy deployments.
