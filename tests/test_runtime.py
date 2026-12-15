"""Offline safety and branch-pinning tests for IVPS runtime/vendor installers."""
import importlib.util
import io
from pathlib import Path
import tarfile
import tempfile
import unittest

BASE = Path(__file__).resolve().parents[1]


def load(name, relative):
    spec = importlib.util.spec_from_file_location(name, BASE / relative)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


runtime = load("ivps_runtime_install", "scripts/install/runtime.py")
sync = load("ivps_runtime_sync", "scripts/sync/runtime.py")
vendor = load("ivps_vendor_apt", "scripts/install/vendor-apt.py")


class RuntimeGuardTests(unittest.TestCase):
    def test_allowed_supported_channels(self):
        self.assertEqual(runtime.branches("nodejs"), ("22", "24", "26"))
        self.assertEqual(runtime.branches("golang"), ("1.26", "1.27"))
        self.assertTrue(runtime.version_for_channel("nodejs", "26", "26.14.2"))
        self.assertFalse(runtime.version_for_channel("nodejs", "24", "26.14.2"))
        self.assertTrue(runtime.version_for_channel("golang", "1.27", "1.27.5"))
        self.assertFalse(runtime.version_for_channel("golang", "1.26", "1.27.5"))
        self.assertGreater(runtime.version_tuple("26.14.1"), runtime.version_tuple("26.9.9"))
        self.assertGreater(runtime.version_tuple("1.27.10"), runtime.version_tuple("1.27.9"))

    def test_upstream_publisher_tls_and_key_pinning(self):
        self.assertEqual(len(sync.NODE_KEYS_COMMIT), 40)
        self.assertGreaterEqual(len(sync.NODE_SIGNERS), 7)
        with self.assertRaises(ValueError):
            sync.download("http://nodejs.org/dist/index.json")
        with self.assertRaises(ValueError):
            sync.download("https://evil.example/bad")
        self.assertIn("55afc97b126f104b8d265b4501f0b945230a33f0",
                      (BASE / "scripts/install/runtime.py").read_text())

    def tar(self, members):
        with tempfile.NamedTemporaryFile(suffix=".tar.gz") as tmp:
            with tarfile.open(tmp.name, "w:gz") as archive:
                for name, kind, value in members:
                    t = tarfile.TarInfo(name)
                    if kind == "link":
                        t.type = tarfile.SYMTYPE
                        t.linkname = value
                    else:
                        data = value.encode()
                        t.size = len(data)
                    archive.addfile(t, None if kind == "link" else io.BytesIO(data))
            yield tmp.name

    def test_reject_tar_path_traversal(self):
        for path in ("../escape", "/tmp/bad", "node-v26.1.1-linux-x64/../../escape"):
            with self.subTest(path=path):
                with tempfile.NamedTemporaryFile(suffix=".tar.gz") as tmp:
                    with tarfile.open(tmp.name, "w:gz") as arch:
                        member = tarfile.TarInfo(path)
                        member.size = 0
                        arch.addfile(member, io.BytesIO(b""))
                    with self.assertRaises(ValueError):
                        runtime.verify_members(tmp.name, "node-v26.1.1-linux-x64")

    def test_reject_symlink_escape(self):
        with tempfile.NamedTemporaryFile(suffix=".tar.gz") as tmp:
            with tarfile.open(tmp.name, "w:gz") as arch:
                t = tarfile.TarInfo("node-v26.1.1-linux-x64/bin/npm")
                t.type = tarfile.SYMTYPE
                t.linkname = "../../../../etc/shadow"
                arch.addfile(t)
            with self.assertRaises(ValueError):
                runtime.verify_members(tmp.name, "node-v26.1.1-linux-x64")


class VendorAptTests(unittest.TestCase):
    def test_mongodb_branches_explicit(self):
        self.assertIn("mongodb-org/9.0", vendor.profile("mongodb", "9.0", "resolute")["source"])
        self.assertIn("mongodb-org/8.0", vendor.profile("mongodb", "8.0", "noble")["source"])
        with self.assertRaises(ValueError):
            vendor.profile("mongodb", "8.0", "resolute")
        with self.assertRaises(ValueError):
            vendor.profile("mongodb", "7.0", "noble")

    def test_nginx_and_mysql_are_from_signed_vendor_repo(self):
        for name,branch in (("nginx","stable"),("nginx","mainline"),
                            ("mysql","8.4"),("redis","official")):
            with self.subTest(product=name):
                cfg = vendor.profile(name, branch, "jammy")
                self.assertIn("signed-by=/usr/share/keyrings/ivps-", cfg["source"])
                self.assertTrue(cfg["key"].startswith("https://"))
        self.assertEqual(vendor.profile("mysql","8.4","noble")["pinned_major"], "8.4")

    def test_php_patch_downgrade_refusal_present(self):
        s = (BASE / "scripts/install/php.sh").read_text()
        self.assertIn("Refusing PHP downgrade", s)
        self.assertIn('dpkg --compare-versions "$active_patch" gt "$PHP_VERSION"', s)


if __name__ == "__main__":
    unittest.main()
