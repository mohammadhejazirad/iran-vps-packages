# Contributing

Open a pull request against `main`. Each new product must have a catalog entry, official upstream URL, clearly documented support matrix, licensing/distribution review, repeatable signed-source acquisition, checksum/manifest validation, and disposable VM installation tests before its catalog status can move to `mirror-beta`.

**Mandatory compatibility release gate:** every product and installer/updater declared supported must pass fresh install, idempotency, update, functional health and failure-path tests on **Ubuntu Server 22.04, 24.04 and 26.04 LTS**. Record a per-product × per-OS evidence matrix (OS/architecture, version, date, logs, outcome, GitHub Actions run) and a real Iran VPS network smoke test. Never label an untested OS as supported, or a passing Ubuntu 24.04 test as proof of all three. Follow [English support policy](docs/en/support-policy.md) and [Persian policy](docs/fa/support-policy.md). Until the three-release gate passes, keep the relevant component beta/unsupported and document the limitation.

Run `bash tests/check-layout.sh` and `python3 -m unittest discover -s tests -v` locally. Never commit vendor binaries, private tokens, credentials, signing private keys or `.env` files. Never disable TLS or APT GPG verification to bypass network restrictions. Keep `main` small; publish packages as versioned GitHub Releases.
