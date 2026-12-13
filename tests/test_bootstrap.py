
from pathlib import Path
import os
import shlex
import subprocess
import tempfile
import unittest
from test_install_behavior import ROOT, bash


class BootstrapBehavior(unittest.TestCase):
    def setup_fixture(self, directory):
        root = Path(directory)
        (root / "install").mkdir()
        (root / "bundle").mkdir()
        # Substitute only host checks and machine inputs, never dispatch or validation.
        template = (ROOT / "scripts/bootstrap.sh").read_text()
        template = template.replace('[[ "$EUID" -eq 0 ]]', 'true').replace(
            '. /etc/os-release', 'ID=ubuntu\nVERSION_ID=24.04\nVERSION_CODENAME=noble')
        template = template.replace('[[ "$(dpkg --print-architecture)" == amd64 ]]', 'true')
        child = (
            '#!/usr/bin/env bash\n'
            'printf "%s|%s|%s\\n" "$*" "${PHP_MINOR:-}" "${COMPOSER_CHANNEL:-}" >> "$EVENTS"\n'
        )
        import hashlib
        digest = hashlib.sha256(child.encode()).hexdigest()
        import re
        template = re.sub(r"(?<=\]=)[a-f0-9]{64}", digest, template)
        (root / "bootstrap.sh").write_text(template)
        for target in ("php", "composer", "docker", "system"):
            (root / f"install/{target}.sh").write_text(child)
        return root

    def execute(self, root, target, apt, mode, local=False):
        script = r'''
export EVENTS="$1/events"
export BOOT_DIR="$1"
export TEST_APT="$3"
export TEST_PAYLOAD="$4"
dpkg-query() {
    if [[ "$TEST_APT" == fresh || "$TEST_APT" == broken ]]; then return 1; fi
    printf installed
}
apt-get() {
    printf 'apt:%s\n' "$*" >> "$EVENTS"
    [[ "$TEST_APT" != broken ]]
}
curl() {
    printf 'curl:%s\n' "$*" >> "$EVENTS"
    local file=""
    while (( $# )); do
      if [[ "$1" == -o ]]; then file="$2"; shift; fi
      shift
    done
    [[ -n "$file" ]] || return 23
    if [[ "$TEST_PAYLOAD" == bad ]]; then
      printf 'not approved\n' > "$file"
    else
      cp "$BOOT_DIR/install/php.sh" "$file"
    fi
}
export -f dpkg-query apt-get curl
if [[ "$5" == local ]]; then
  bash "$1/bootstrap.sh" "$2" --from-dir "$1/bundle"
else
  bash "$1/bootstrap.sh" "$2"
fi
'''
        return bash(script, root, target, apt, mode, "local" if local else "online")

    def test_ubuntu_fresh_installs_prerequisites_then_php84(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.setup_fixture(tmp)
            result = self.execute(root, "php84", "fresh", "valid")
            self.assertEqual(result.returncode, 0, result.stderr)
            events = (root / "events").read_text().splitlines()
            self.assertTrue(events[0].startswith("apt:"))
            self.assertIn("jq gnupg curl ca-certificates", events[1])
            self.assertTrue(events[2].startswith("curl:"))
            self.assertEqual(events[3], "|8.4|")

    def test_local_mode_verifies_launched_installer_without_curl(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.setup_fixture(tmp)
            result = self.execute(root, "composer-lts", "installed", "valid", local=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((root / "events").read_text().strip(), f"--from-dir {root}/bundle||lts")

    def test_corrupt_installer_never_executes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.setup_fixture(tmp)
            result = self.execute(root, "docker", "installed", "bad")
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("checksum mismatch", result.stderr)
            self.assertEqual(len((root / "events").read_text().splitlines()), 1)

    def test_apt_failure_and_unknown_target_never_download(self):
        for target, apt in (("php83", "broken"), ("unknown", "installed")):
            with self.subTest(target=target), tempfile.TemporaryDirectory() as tmp:
                root = self.setup_fixture(tmp)
                result = self.execute(root, target, apt, "valid")
                self.assertNotEqual(result.returncode, 0)
                log = root / "events"
                self.assertNotIn("curl:", log.read_text() if log.exists() else "")

    def test_system_target_is_forwarded_without_package_mirror(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.setup_fixture(tmp)
            result = self.execute(root, "nginx", "installed", "valid")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("\nnginx||\n", (root / "events").read_text())

    def test_exact_published_one_line_checks_bootstrap_before_root(self):
        lines = [line for line in (ROOT / "README.md").read_text().splitlines()
                 if line.startswith("bash -c ") and line.endswith(" -- php84")]
        self.assertEqual(len(lines), 1)
        argv = shlex.split(lines[0])
        argv[0] = "/bin/bash"
        argv[2] = argv[2].replace('. /etc/os-release;', 'ID=ubuntu;')
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name, commands in {
                "id": "echo 0",
                "bash": 'printf "%s" "$2" > "$WORK/ran"',
                "curl": 'while (($#)); do if [[ "$1" == -o ]]; then cp "$PAYLOAD" "$2"; exit; fi; shift; done; exit 23',
            }.items():
                f = root / name
                f.write_text("#!/bin/bash\n" + commands + "\n")
                f.chmod(0o755)
            bogus = root / "bogus"
            bogus.write_text("invalid")
            for path, should_run in [(bogus, False), (ROOT / "scripts/bootstrap.sh", True)]:
                env = {**os.environ, "PATH": f"{root}:{os.environ['PATH']}", "WORK": str(root), "PAYLOAD": str(path)}
                run = subprocess.run(argv, env=env, text=True, capture_output=True, timeout=10)
                self.assertEqual(run.returncode == 0, should_run, run.stderr)
                if should_run:
                    self.assertEqual((root / "ran").read_text(), "php84")
                else:
                    self.assertFalse((root / "ran").exists())


if __name__ == "__main__":
    unittest.main()
