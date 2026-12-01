# Offline / restricted-network transfer

Download **all** files belonging to a single version-tagged Release plus `SHA256SUMS` on a connected machine. Verify checksums before transfer, e.g. `sha256sum -c SHA256SUMS`. Do not mix Docker and PHP assets. The checksum file on the same Release is not independent vendor authenticity proof.

Copy the whole set using `scp -P SSH_PORT *.deb SHA256SUMS USER@SERVER:/tmp/ivps/` (create the directory on the server first). On the VPS re-run `sha256sum -c SHA256SUMS`. Inspect each package with `dpkg-deb -f FILE.deb Package Architecture Version`, and simulate `sudo apt-get -s install ./*.deb` before `sudo apt-get install ./*.deb`. Stop if APT plans unexpected removals.

Ubuntu base dependencies still require a working distro mirror. This is not a fully air-gapped dependency closure or an offline apt repository.
