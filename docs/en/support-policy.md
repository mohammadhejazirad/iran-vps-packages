# Mandatory Ubuntu Server compatibility and release-quality policy

> **This is a binding project target / Definition of Done, not a claim of existing compatibility.** Do not advertise a product as fully supported or production-ready without independently verified test evidence on all three supported Ubuntu Server releases.

## Required OS coverage

Every installer, updater, version switcher, extension, service, and user-facing lifecycle command must be engineered and tested on the following **three Ubuntu Server LTS versions**:

| Required OS | Codename | Required by project | Current mirror-backed installer status |
| --- | --- | --- | --- |
| **Ubuntu Server 22.04 LTS** | Jammy | **Mandatory** | Current PHP / Docker / Composer mirror installers are not certified on this release |
| **Ubuntu Server 24.04 LTS** | Noble | **Mandatory** | Existing PHP / Docker / Composer mirror installers are amd64-only beta; not fully production-certified |
| **Ubuntu Server 26.04 LTS** | Resolute | **Mandatory** | Current PHP / Docker / Composer mirror installers are not certified on this release |

The requirement applies to **every product advertised as installable or updatable**, including Docker, PHP and PHP-FPM, PHP extensions, Composer, Node.js, PostgreSQL, MongoDB, Go, Rust, Redis, MySQL, MariaDB, Nginx, Certbot, and later additions. A catalog entry marked *planned* is not an implemented installer. Unsupported products must be disclosed as such, never silently installed from an unverified source.

The current mirror baseline architecture is **amd64**. Claiming arm64 or another architecture requires equivalent, separate evidence for all three OS versions. Reject untested OS/architecture combinations explicitly.

## Definition of reliable behavior

On a healthy system meeting documented prerequisites, a supported operation must finish with **exit code 0, correct installed version, healthy services and functional verification**. Re-running it must be safe. External failures (unreachable CDN, broken APT mirror, network outage) cannot be eliminated: the installer must instead **fail clearly and nonzero, preserve the last healthy state where feasible, and avoid false-positive success or destructive side effects**.

## Mandatory acceptance criteria — per product, per OS

1. **Preflight:** verify OS/version, CPU architecture, package manager, systemd, dependencies, memory, disk, access rights and network requirements; reject incompatibilities before modifying the host.
2. **Fresh install:** install on a clean disposable Ubuntu Server image; verify exact versions, executable paths, dependency resolution, permissions, service and CLI smoke checks.
3. **Idempotency:** run install twice without corrupting existing state, replacing unmanaged configuration or deleting packages.
4. **Update path:** upgrade an already installed version, validate before and after, reject unintended downgrades, removals, repo changes, channel switching and surprise service restarts.
5. **Version selection and recovery:** prove PHP 8.4-to-8.5 side-by-side installation, explicit global CLI selection across shell sessions, isolated FPM sockets and correct extensions; document and exercise rollback/recovery wherever implemented. **Universal rollback is not implemented yet.**
6. **Functional tests:** PHP execution/extensions/FPM; Docker Engine/Compose/Buildx and an actual test container using available or preloaded images; Composer, Node.js, Go and Rust sample programs; Redis and databases via authenticated local smoke queries, persistence across updates and product-specific backup/restore; Nginx configuration check and controlled service reload.
7. **Iran network failure cases:** invalid DNS, TLS failures, HTTP errors, partial/slow transfers, timeouts, rate limits, GitHub Release CDN redirects, mismatched checksums and signatures. Use bounded retries, actionable errors and no TLS/GPG bypasses; do not claim offline/cache recovery unless implemented and tested.
8. **Safety:** APT simulation, no automatic unrelated package removal, no unintended public ports, no leaked credentials, no unrequested changes to APT repositories or global PHP, no silent data deletion.
9. **Operations and docs:** provide per-OS install/update prerequisites, known limits, service/log diagnostics, expected results and a documented recovery path.

## Test and CI gates

- Every installer/updater PR must pass Bash syntax and ShellCheck, unit/negative-input tests, manifest and integrity checks.
- Full install, update and fault-injection integration tests must run on **three distinct disposable environments: Ubuntu Server 22.04, 24.04, 26.04**. One passing Ubuntu 24.04 GitHub Actions job does not demonstrate three-release compatibility.
- If a GitHub-hosted runner image is unavailable, use isolated VMs, QEMU or self-hosted ephemeral runners; never silently skip the OS.
- Validate a separate test VPS in Iran to check real GitHub API, Release CDN and Ubuntu APT mirror access.
- Record OS version, architecture, tool/package version, source release/SHA, date, logs, expected and actual outcomes, and Pass/Fail for every product × OS combination.
- **Missing or failing cells remain unverified/unsupported.** Do not mark a feature production-ready until required evidence exists across the matrix.

## Release policy

The objective is a predictable, high-quality, non-destructive install/update experience on all three Ubuntu LTS versions, not an impossible guarantee that external networks or broken hosts never fail. Fail closed with a clear diagnosis when supported preconditions cannot be met. Current implementation restrictions are documented in [installation.md](installation.md); main mirror-backed installers still target Ubuntu 24.04 amd64 only.
