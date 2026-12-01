# Security Policy | سیاست امنیتی

## Reporting a vulnerability

Please avoid publishing a working exploit in a public issue. Use GitHub's **Report a vulnerability / private vulnerability reporting** feature if enabled for this repository. Otherwise, contact the maintainer privately through their GitHub profile and request a secure reporting channel before sharing sensitive details. **Never include tokens, private keys, IP addresses, or server credentials in public issues.**

## Trust model

1. The downloader job uses HTTPS and the official Docker/Sury APT repository with a fingerprint-pinned signing key; APT validates signed upstream metadata.
2. Downloaded `.deb` files are verified against that signed APT metadata during acquisition, then additionally hashed and packaged into versioned GitHub Releases.
3. The VPS installation helper checks HTTPS GitHub Release metadata, the per-release SHA-256 list, package names, architecture, and APT simulation before installation.
4. **The Release SHA256SUMS is not an independent signature**: if the GitHub maintainer account is compromised, both binaries and checksums could be modified. Production deployment needs additional independent provenance/signing and pinned release digests.
5. No `curl | sudo bash`, `trusted=yes`, `--allow-unauthenticated`, unchecked custom PPA, weak TLS mode, secret commits, or automatically exposed database ports.
6. GitHub Actions use minimal `contents: read` for CI and `contents: write` for releases, no external PR secrets, and pinned first-party checkout SHA.
7. Existing package conflicts are not silently removed. Root install scripts should be inspected and pinned to reviewed Git commit revisions.

## Limitations

- Tested host target: Ubuntu 24.04 amd64 for Docker and PHP mirror packages. Other operating systems must not be assumed supported.
- Standard Ubuntu dependencies are NOT mirrored. Internet/CDN access and normal Ubuntu mirrors are still required.
- Scheduled GitHub Actions are best-effort and can be delayed. Monitor Release and CI status.
- Database administration, hardening, backups, TLS, and host firewall changes are outside initial bootstrap scripts. Protect network services before use.
- Third-party licenses and their redistribution terms require ongoing review; a package being publicly downloadable does not automatically confer mirror rights.
- Release retention and GitHub's platform rules still apply.
