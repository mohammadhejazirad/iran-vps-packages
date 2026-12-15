#!/usr/bin/env python3
"""IVPS guarded official signed APT repositories on Ubuntu 22/24/26.

This installer uses upstream vendor APT endpoints, not an IVPS GitHub mirror.
It preserves existing branch/configuration and rejects major upgrades.
"""
import argparse
import fcntl
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

MARK = "# managed-by: iran-vps-packages vendor-apt"
NGINX_KEYS = {
    "8540A6F18833A80E9C1653A42FD21310B49F6B46",
    "573BFD6B3D8FBC641079A6ABABF5BD827BD9BF62",
    "9E9BE90EACBCDE69FE9B204CBCDCD8A38D88A2B3",
}
MYSQL_KEYS = {"BCA43417C3B485DD128EC6D4B7B3B788A8D3785C"}


def fail(message):
    raise ValueError(message)


def command(*args, output=False):
    return subprocess.run(
        list(args), check=True, text=True, timeout=600,
        stdout=subprocess.PIPE if output else None,
        stderr=subprocess.PIPE if output else None
    ).stdout if output else None


def ubuntu():
    data = dict(line.split("=", 1) for line in Path("/etc/os-release").read_text().splitlines() if "=" in line)
    data = {k: v.strip('"') for k, v in data.items()}
    mapping = {"22.04": "jammy", "24.04": "noble", "26.04": "resolute"}
    version = data.get("VERSION_ID")
    if data.get("ID") != "ubuntu" or version not in mapping or data.get("VERSION_CODENAME") != mapping[version]:
        fail("Supported Ubuntu Server 22.04, 24.04, 26.04 only")
    if command("dpkg", "--print-architecture", output=True).strip() != "amd64":
        fail("Vendor APT installer currently supports amd64")
    return mapping[version]


def profile(product, branch, distro):
    key_path = f"/usr/share/keyrings/ivps-{product}.gpg"
    if product == "mongodb":
        if branch not in ("8.0", "9.0"):
            fail("MongoDB channels are 8.0 and 9.0")
        return {
            "key": f"https://pgp.mongodb.com/server-{branch.split('.')[0]}.asc",
            "source": (f"deb [arch=amd64 signed-by={key_path}] "
                       f"https://repo.mongodb.org/apt/ubuntu {distro}/mongodb-org/{branch} multiverse"),
            "package": "mongodb-org", "probe": "mongodb-org-server", "service": "mongod",
            "expected_keys": set(), "pinned_major": branch,
        }
    if product == "mysql":
        if branch != "8.4":
            fail("Only vendor MySQL 8.4 LTS is supported")
        return {
            "key": "https://repo.mysql.com/RPM-GPG-KEY-mysql-2025",
            "source": (f"deb [arch=amd64 signed-by={key_path}] "
                       f"https://repo.mysql.com/apt/ubuntu {distro} mysql-8.4-lts"),
            "package": "mysql-server", "probe": "mysql-community-server", "service": "mysql",
            "expected_keys": MYSQL_KEYS, "pinned_major": "8.4",
        }
    if product == "nginx":
        if branch not in ("stable", "mainline"):
            fail("Nginx must be stable or mainline")
        repo = ("https://nginx.org/packages/ubuntu" if branch == "stable" else
                "https://nginx.org/packages/mainline/ubuntu")
        return {
            "key": "https://nginx.org/keys/nginx_signing.key",
            "source": f"deb [arch=amd64 signed-by={key_path}] {repo} {distro} nginx",
            "package": "nginx", "probe": "nginx", "service": "nginx",
            "expected_keys": NGINX_KEYS, "pinned_major": None,
        }
    if product == "redis":
        if branch != "official":
            fail("Redis channel must be official")
        return {
            "key": "https://packages.redis.io/gpg",
            "source": f"deb [arch=amd64 signed-by={key_path}] https://packages.redis.io/deb {distro} main",
            "package": "redis", "probe": "redis-server", "service": "redis-server",
            "expected_keys": set(), "pinned_major": None,
        }
    fail("Unknown package")


def fetch_key(url):
    u = urllib.parse.urlsplit(url)
    allowed = {"pgp.mongodb.com", "repo.mysql.com", "nginx.org", "packages.redis.io"}
    if u.scheme != "https" or u.hostname not in allowed or u.username:
        fail("Invalid official key URL")
    class Redirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, new):
            x = urllib.parse.urlsplit(new)
            if x.scheme != "https" or x.hostname not in allowed or x.username:
                fail("Unsafe key redirect")
            return super().redirect_request(req, fp, code, msg, headers, new)
    with urllib.request.build_opener(Redirect()).open(url, timeout=60) as response:
        payload = response.read(500001)
    if not payload or len(payload) > 500000:
        fail("Vendor key is empty or oversized")
    return payload


def installed(product):
    pkg = {"mongodb": "mongodb-org-server", "mysql": "mysql-community-server",
           "nginx": "nginx", "redis": "redis-server"}[product]
    try:
        return command("dpkg-query", "-W", "-f=${Version}", pkg, output=True).strip()
    except subprocess.CalledProcessError:
        return None


def series(version):
    found = re.search(r"([0-9]+[.][0-9]+)", version or "")
    return found.group(1) if found else None


def preflight(args, cfg, source, key):
    existing = installed(args.product)
    if args.action == "update" and not existing:
        fail("No existing vendor server installation. Install first.")
    if existing and not source.exists() and not args.verify_only:
        fail("Existing server is unmanaged: refusing to silently migrate to a new vendor")
    if existing and cfg["pinned_major"] and series(existing) != cfg["pinned_major"]:
        fail(f"Installed branch is {existing}; refusing major-version migration")
    if args.product == "mysql":
        output = subprocess.run(["dpkg-query", "-W", "-f=${Status}", "mariadb-server"],
                                capture_output=True, text=True).stdout
        if output.startswith("install ok installed"):
            fail("MariaDB is installed; cannot transparently replace it with MySQL")
        if Path("/var/lib/mysql").exists() and not existing:
            fail("Existing MySQL data directory; refusing unmanaged migration")
    for path in (source, key):
        if path.is_symlink():
            fail(f"Unsafe existing symlink: {path}")
    if source.exists():
        expected = MARK + "\n" + cfg["source"] + "\n"
        if source.read_text() != expected:
            fail("Existing vendor repository is unmanaged or belongs to a different branch")
    elif args.action == "update":
        fail("No IVPS-managed APT source. Refusing migration/downgrade.")
    if args.action == "update" and not key.exists():
        fail("Vendor signing key disappeared; refuse update")


def install_key(cfg, dest, working):
    key_text = working / "vendor.asc"
    key_text.write_bytes(fetch_key(cfg["key"]))
    listed = command("gpg", "--batch", "--with-colons", "--show-keys", str(key_text), output=True)
    observed = {ln.split(":")[9].upper() for ln in listed.splitlines() if ln.startswith("fpr:")}
    if not observed:
        fail("Key does not have a GPG fingerprint")
    if cfg["expected_keys"] and not observed.intersection(cfg["expected_keys"]):
        fail("Vendor key does not match pinned official fingerprint")
    dearmored = working / "vendor.gpg"
    # Several official vendors distribute their APT keyring as a binary GPG
    # file, not ASCII armor. gpg --dearmor can return success without writing
    # a file for an already-binary key; preserve the verified binary format.
    if key_text.read_bytes().startswith(b"-----BEGIN PGP PUBLIC KEY BLOCK-----"):
        command("gpg", "--batch", "--yes", "--dearmor", "-o", str(dearmored), str(key_text))
        if not dearmored.is_file() or not dearmored.stat().st_size:
            fail("Failed to dearmor official vendor public key")
    else:
        shutil.copyfile(key_text, dearmored)
    shutil.copyfile(dearmored, dest)
    dest.chmod(0o644)


def apt_candidate(pkg):
    output = command("apt-cache", "policy", pkg, output=True)
    match = re.search(r"^\s*Candidate:\s*(\S+)", output, re.M)
    return match.group(1) if match else None


def check_candidate(args, cfg):
    candidate = apt_candidate(cfg["probe"])
    if not candidate or candidate == "(none)":
        fail("Signed vendor repository has no usable package for this Ubuntu release")
    if cfg["pinned_major"] and series(candidate) != cfg["pinned_major"]:
        fail(f"Vendor candidate {candidate} is outside chosen {args.product} branch")
    # MongoDB officially supports Ubuntu 26.04 only from these patch
    # baselines. Do not silently install older packages under Resolute.
    if args.product == "mongodb" and ubuntu() == "resolute":
        floor = "8.0.37" if args.channel == "8.0" else "9.0.4"
        if subprocess.run(["dpkg", "--compare-versions", candidate, "lt", floor]).returncode == 0:
            fail(f"MongoDB {args.channel} on Ubuntu 26.04 needs >= {floor} (found {candidate})")
    old = installed(args.product)
    if args.product == "redis" and old and series(old) and series(candidate):
        if series(old).split(".")[0] != series(candidate).split(".")[0]:
            fail(f"Redis major upgrade {old} -> {candidate} requires an explicit migration plan")
    if old and subprocess.run(["dpkg", "--compare-versions", candidate, "lt", old]).returncode == 0:
        fail(f"Downgrade rejected: {old} -> {candidate}")
    if args.product == "nginx":
        policy = command("apt-cache", "policy", "nginx", output=True)
        if "nginx.org/packages/" not in policy:
            fail("nginx.org does not provide an installable signed repository")
    return candidate


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("install", "update"))
    parser.add_argument("product", choices=("mongodb", "mysql", "nginx", "redis"))
    parser.add_argument("channel")
    parser.add_argument("--allow-service-restart", action="store_true")
    parser.add_argument("--backup-confirmed", action="store_true")
    parser.add_argument("--verify-only", action="store_true", help="Check signed vendor APT metadata without installing")
    args = parser.parse_args()
    if os.geteuid() != 0:
        fail("Run with sudo")
    os.environ["DEBIAN_FRONTEND"] = "noninteractive"
    if args.action == "update" and (
        not args.allow_service_restart or
        (args.product in ("mongodb", "mysql", "redis") and not args.backup_confirmed)
    ):
        fail("Updates require --allow-service-restart; database updates also require --backup-confirmed")
    distro = ubuntu()
    cfg = profile(args.product, args.channel, distro)
    source = Path(f"/etc/apt/sources.list.d/ivps-{args.product}.list")
    key = Path(f"/usr/share/keyrings/ivps-{args.product}.gpg")
    with Path("/var/lock/ivps-vendor-apt.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        preflight(args, cfg, source, key)
        fresh = not source.exists()
        if args.action == "update" and args.product == "nginx":
            command("nginx", "-t")
        work = Path(tempfile.mkdtemp(prefix="ivps-vendor-apt-"))
        try:
            if fresh:
                key.parent.mkdir(parents=True, exist_ok=True)
                source.parent.mkdir(parents=True, exist_ok=True)
                install_key(cfg, key, work)
                source.write_text(MARK + "\n" + cfg["source"] + "\n")
                source.chmod(0o644)
            command("apt-get", "-o", "Acquire::Retries=3", "update")
            selected = check_candidate(args, cfg)
            if args.verify_only:
                print(f"Verified signed APT {args.product} {args.channel} candidate: {selected}")
                if fresh:
                    source.unlink(missing_ok=True)
                    key.unlink(missing_ok=True)
                return
            pkgs = [cfg["package"]]
            if args.action == "update" and cfg["probe"] != cfg["package"]:
                pkgs.append(cfg["probe"])
            flags = ["-y", "--no-install-recommends", "--no-remove"]
            if args.action == "update":
                flags.append("--only-upgrade")
            plan = command("apt-get", "-s", "install", *flags, *pkgs, output=True)
            if re.search(r"^Remv ", plan, re.M):
                fail("APT proposed deleting installed packages")
            command("apt-get", "install", *flags, *pkgs)
            check = {
                "mongodb": ("mongod", "--version"),
                "mysql": ("mysql", "--version"),
                "redis": ("redis-server", "--version"),
                "nginx": ("nginx", "-v")
            }
            command(*check[args.product])
            if args.product == "nginx":
                command("nginx", "-t")
            command("systemctl", "is-active", "--quiet", cfg["service"])
            print(f"IVPS {args.product} ({args.channel}): {args.action} successful")
        except Exception:
            if fresh:
                source.unlink(missing_ok=True)
                key.unlink(missing_ok=True)
            raise
        finally:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError, urllib.error.URLError) as exc:
        print("IVPS vendor APT refused: " + str(exc), file=sys.stderr)
        raise SystemExit(1)
