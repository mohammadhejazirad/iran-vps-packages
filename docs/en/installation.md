# VPS installation and operations (English)

**Mandatory project target:** fully test every published installer and updater on **Ubuntu Server 22.04 / 24.04 / 26.04 LTS**. **This is not yet a claim of existing support:** the mirror-backed recipes below currently target Ubuntu 24.04 amd64. Read the [required compatibility and acceptance policy](support-policy.md).

> Preview release: test on a disposable Ubuntu 24.04 amd64 VM before using production hosts. Back up the system.

## Prerequisites

The public `ivps` command is installed using `scripts/ivps.sh self-update` from the default branch. The current mirror-backed PHP/Docker/Composer profiles still target Ubuntu 24.04 amd64; Ubuntu 22.04 and 26.04 are project requirements, **not certified mirror install targets yet**. See [the project support policy](support-policy.md).

- **Ubuntu Server 24.04 amd64** for release-backed Docker and PHP.
- Access to `api.github.com`, `raw.githubusercontent.com`, and **the actual GitHub Release asset redirect hosts**.
- Working normal Ubuntu APT mirrors for base dependencies, sudo, and free disk space.

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl jq gnupg coreutils util-linux
```

## Docker Engine, Compose, Buildx

[Inspect the script](../../scripts/install/docker.sh), or paste into a disposable VPS:

```bash
curl -fsSLo /tmp/ivps-docker.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/docker.sh && sudo bash /tmp/ivps-docker.sh
```

The installer finds the newest published version-tagged Docker release, downloads exactly five `.deb` packages, checks SHA-256, architecture and package metadata, simulates the APT change, and stops if APT plans to remove installed packages. Existing conflicting Docker packages are **not removed automatically**.

```bash
sudo systemctl status docker --no-pager
sudo docker version
sudo docker compose version
sudo docker buildx version
```

Do not add users to the root-equivalent `docker` group without understanding the privileges.

## Official PHP.net 8.3, 8.4, 8.5 — side-by-side source builds

The publisher fetches unmodified PHP source archives and official release-manager signatures **only from [PHP.net](https://www.php.net/downloads.php)**, checks the official SHA-256 API, pins signing-key fingerprints from [PHP GPG keys](https://www.php.net/gpg-keys.php) and publishes source-only GitHub Releases (tags `php-src-8.x.y`). Legacy third-party Sury DEB Releases are not used by this installer.

**Supported target:** Ubuntu 24.04 amd64 and systemd. PHP is compiled **on the VPS**. The compiler and library development packages come from configured Ubuntu OS repositories. Allow several GB of disk space and adequate RAM/swap.

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.3 bash /tmp/ivps-php.sh
sudo PHP_MINOR=8.4 bash /tmp/ivps-php.sh
sudo PHP_MINOR=8.5 bash /tmp/ivps-php.sh
```

The script verifies the release archive SHA-256 and its PHP release-manager GPG signature **again on the server**, builds CLI, FPM, and extensions for Laravel, and stores each version separately at `/opt/iran-vps/php/8.x/current/bin/php`. The services `ivps-php83`, `ivps-php84` and `ivps-php85` listen on separate local Unix sockets `/run/ivps-php83/fpm.sock`, etc. Select the appropriate socket per Nginx application. The system `/usr/bin/php` remains untouched. PHP 8.5 includes built-in OPcache.

```bash
/opt/iran-vps/php/8.3/current/bin/php -v
/opt/iran-vps/php/8.4/current/bin/php -m
sudo systemctl status ivps-php85 --no-pager
```

Test source builds on disposable VPS instances before production. Successful publication of verified PHP source does not alone certify that compiling on all hosts will succeed.

## Standard Ubuntu repository packages

```bash
curl -fsSLo /tmp/ivps-system.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/system.sh && sudo bash /tmp/ivps-system.sh nginx
```

Allowed package profiles: `nginx`, `mysql`, `postgresql`, `redis`, `git`, and `certbot`. No firewall rule or network exposure is added; configure authentication and binding before exposing a service.

## Composer — verified Stable and LTS mirror

This project mirrors the **original unmodified `composer.phar`** from [getcomposer.org/download](https://getcomposer.org/download/). Before publishing, the GitHub Actions job compares the PHAR SHA-256 against Composer.org's own checksum and verifies its upstream `composer/composer` GitHub artifact attestation. It then publishes a checksum manifest with a version-tagged public GitHub Release. **The official Composer installer is not redistributed** (per the upstream download page's guidance). This is a community mirror, not the official hosting service.

Prerequisites: Ubuntu 24.04, PHP CLI, `curl`, `jq`, and network access to the GitHub Release asset CDN. The script auto-detects the isolated PHP 8.5, 8.4 or 8.3 installations from this repository, then system PHP. Set `COMPOSER_PHP_BIN` to an absolute executable PHP path to override it.

**Latest Composer Stable:**

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo COMPOSER_CHANNEL=stable bash /tmp/ivps-composer.sh
```

**Composer 2.2 LTS:**

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo COMPOSER_CHANNEL=lts bash /tmp/ivps-composer.sh
```

**Pin a specific published version and a PHP interpreter:**

```bash
sudo COMPOSER_CHANNEL=stable COMPOSER_VERSION=2.11.3 COMPOSER_PHP_BIN=/opt/iran-vps/php/8.4/current/bin/php bash /tmp/ivps-composer.sh
```

**Verify:**

```bash
composer --version
readlink /opt/iran-vps/composer/current
```

The mirror stores versioned PHARs under `/opt/iran-vps/composer/releases/` and manages a launcher at `/usr/local/bin/composer`. It refuses to overwrite a Composer launcher it did not create. Run the same script again to update or select a different channel. The server does **not** need direct access to getcomposer.org, but does need access to GitHub Releases and their download redirects.

**Important:** Composer is a package manager. Mirroring the Composer PHAR does **not** mirror third-party packages from Packagist or other configured repositories. `composer install` / `composer update` still need separate package access. Review downloaded root scripts and pin a tested Git commit in production.

## Chrome for Testing

The separate [Chrome for Testing project](https://github.com/mohammadhejazirad/install-google-chrome-server) publishes Linux archives. Follow its README and system dependencies guide.

## Read-only network diagnostic

```bash
curl -fsSLo /tmp/ivps-doctor.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/doctor.sh && bash /tmp/ivps-doctor.sh
```

A reachable GitHub page does not imply a reachable Release asset CDN. If a host blocks these redirects, download the **complete, verified Release package set** from another machine and follow the [offline guide](offline.md).

## Security and troubleshooting

- `No published release`: maintainer must first complete GitHub Actions successfully.
- Checksum mismatch: stop and discard files; never force the installation.
- Removal in APT simulation: fix package conflicts first; the script will not uninstall other services.
- DNS or connection resets: fix access or use verified offline transfer. Never disable TLS/GPG validation.
- One-liners execute downloaded root-level code: inspect scripts first and pin a trusted commit for production.
- Release hashes match the Release but are not independent vendor signatures; upstream APT metadata signature verification is the primary trust gate in the publisher workflow.
