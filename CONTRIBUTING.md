# Contributing

Open a pull request against `main`. Each new product must have a catalog entry, official upstream URL, clearly documented support matrix, licensing/distribution review, repeatable signed-source acquisition, checksum/manifest validation, and disposable VM installation tests before its catalog status can move to `mirror-beta`.

Run `bash tests/check-layout.sh` and `python3 -m unittest discover -s tests -v` locally. Never commit vendor binaries, private tokens, credentials, signing private keys or `.env` files. Never disable TLS or APT GPG verification to bypass network restrictions. Keep `main` small; publish packages as versioned GitHub Releases.
