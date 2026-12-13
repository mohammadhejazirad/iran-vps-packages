"""Non-root behavioral fixtures; no network, system services, or host files changed."""
import hashlib
import pathlib
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


def script(name):
    return (ROOT / f"scripts/install/{name}.sh").read_text()


def block(source, begin, end):
    return source[source.index(begin):source.index(end, source.index(begin))]


def bash(code, *args):
    return subprocess.run(
        ["bash", "-Eeuo", "pipefail", "-c", code, "_", *map(str, args)],
        text=True, capture_output=True, timeout=15,
    )


class InstallBehavior(unittest.TestCase):
    def test_exact_hashes_all_installers(self):
        for product in ["docker", "php", "composer"]:
            fn = block(script(product), "verify_hash_list() (", "\n)\n") + "\n)\n"
            with self.subTest(product=product), tempfile.TemporaryDirectory() as tmp:
                wd = pathlib.Path(tmp)
                (wd / "a.deb").write_bytes(b"fixture A")
                (wd / "b.deb").write_bytes(b"fixture B")
                ha = hashlib.sha256(b"fixture A").hexdigest()
                hb = hashlib.sha256(b"fixture B").hexdigest()
                command = fn + 'work="$1"; verify_hash_list a.deb b.deb'
                cases = {
                    "exact": (f"{ha}  a.deb\n{hb}  b.deb\n", True),
                    "duplicate": (f"{ha}  a.deb\n{ha}  a.deb\n", False),
                    "incomplete": (f"{ha}  a.deb\n", False),
                    "wrong hash": (f"{hb}  a.deb\n{ha}  b.deb\n", False),
                    "wrong filename": (f"{ha}  a.deb\n{hb}  c.deb\n", False),
                    "malformed": (f"{ha}  a.deb\n# ignored by some checksum tools\n{hb}  b.deb\n", False),
                }
                for name, (payload, ok) in cases.items():
                    with self.subTest(case=name):
                        (wd / "SHA256SUMS").write_text(payload)
                        result = bash(command, tmp)
                        self.assertEqual(result.returncode == 0, ok, result.stderr)
                (wd / "SHA256SUMS").write_text(cases["exact"][0])
                valid = hashlib.sha256((wd / "SHA256SUMS").read_bytes()).hexdigest()
                for pin, ok in [(valid, True), ("0"*64, False)]:
                    result = bash('export IVPS_SHA256SUMS_DIGEST="$2"\n' + command, tmp, pin)
                    self.assertEqual(result.returncode == 0, ok, result.stderr)

    def test_opcache_configuration_newlines(self):
        cmd = next(line for line in script("php").splitlines() if "Load official OPcache extension" in line)
        with tempfile.TemporaryDirectory() as tmp:
            wd = pathlib.Path(tmp)
            (wd / "etc").mkdir()
            result = bash('prefix="$1"\n' + cmd, tmp)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((wd / "etc/php.ini").read_text().splitlines()[-1], "zend_extension=opcache")

    def test_php_activation_and_rollback(self):
        src = script("php")
        cleanup = block(src, 'new_install=""', "trap 'exit 130'")
        # Run the real activation tail + EXIT handler with systemd and health
        # responses stubbed, on temporary links only.
        activate = src[src.index('previous=""', src.index('unit_path=')):]
        for mode, ok, restores in [
            ("ok", True, False), ("config-failure", False, False),
            ("restart-failure", False, True), ("inactive", False, True),
            ("bad-health", False, True), ("enable-failure", False, True),
        ]:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as tmp:
                wd = pathlib.Path(tmp)
                (wd / "work").mkdir()
                (wd / "old").mkdir()
                (wd / "new/sbin").mkdir(parents=True)
                probe = wd / "new/sbin/php-fpm"
                probe.write_text('#!/bin/sh\n[ "$TEST_MODE" != config-failure ]\n')
                probe.chmod(0o755)
                (wd / "current").symlink_to(wd / "old")
                lib = r'''
root="$1"; work="$root/work"; prefix="$root/new"
service_dir="$root"; socket="$root/fpm.sock"; PHP_MINOR=8.4; PHP_VERSION=8.4.28; unit=ivps-php84.service
export TEST_MODE="$2"
systemctl() {
  local current="$(readlink "$root/current")"
  printf '%s %s\n' "$1" "$current" >> "$root/service-calls"
  case "$1" in
    daemon-reload|stop|disable) return 0 ;;
    is-enabled) echo disabled; return 1 ;;
    is-active) [[ "$TEST_MODE" != inactive || "$current" == "$root/old" ]] ;;
    enable) [[ "$TEST_MODE" != enable-failure ]] ;;
    restart) [[ "$TEST_MODE" != restart-failure || "$current" == "$root/old" ]] ;;
    *) return 8 ;;
  esac
}
fpm_ready() { [[ "$TEST_MODE" != bad-health ]]; }
'''
                r = bash(lib + cleanup + "\n" + activate, tmp, mode)
                self.assertEqual(r.returncode == 0, ok, r.stderr)
                self.assertEqual((wd / "current").readlink(), wd / ("new" if ok else "old"))
                self.assertFalse((wd / "work").exists())
                if restores:
                    self.assertIn(f"restart {wd}/old", (wd / "service-calls").read_text())


if __name__ == "__main__":
    unittest.main()
