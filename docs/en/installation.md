# VPS installation and operations (English)

> Preview release: test on a disposable Ubuntu 24.04 amd64 VM before using production hosts. Back up the system.

## Prerequisites

- **Ubuntu Server 24.04 amd64** for release-backed Docker and PHP.
- Access to `api.github.com`, `raw.githubusercontent.com`, and **the actual GitHub Release asset redirect hosts**.
- Working normal Ubuntu APT mirrors for base dependencies, sudo, and free disk space.

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl jq coreutils util-linux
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

## PHP 8.4 or 8.5, Laravel profile

[Inspect PHP installer](../../scripts/install/php.sh).

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.4 bash /tmp/ivps-php.sh
```

Replace `PHP_MINOR=8.4` with `8.5` to request the other PHP minor release. The profile includes PHP CLI/FPM, common, readline, MySQL, PostgreSQL, SQLite, XML, mbstring, curl, zip, bcmath, intl and GD. OPcache is a separate package for PHP 8.4, but is built into PHP 8.5 and must not be requested as `php8.5-opcache`. Base system dependencies still come from standard Ubuntu mirrors. Check for older Ondřej PPA or Sury repositories before mixing PHP sources. This script **does not** configure Nginx or Laravel.

## Standard Ubuntu repository packages

```bash
curl -fsSLo /tmp/ivps-system.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/system.sh && sudo bash /tmp/ivps-system.sh nginx
```

Allowed package profiles: `nginx`, `mysql`, `postgresql`, `redis`, `git`, and `certbot`. No firewall rule or network exposure is added; configure authentication and binding before exposing a service.

## Composer (upstream-only)

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo bash /tmp/ivps-composer.sh
```

Requires installed PHP and access to `getcomposer.org`; checks the official installer SHA-384. **Not yet a GitHub mirror**.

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
