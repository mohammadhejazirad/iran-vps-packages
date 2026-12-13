"""Database mirror guardrails: no host installation or upstream fetch."""
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

path = Path(__file__).resolve().parents[1] / "scripts/install/database.py"
spec = importlib.util.spec_from_file_location("ivps_db", path)
db = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = db
spec.loader.exec_module(db)


def row(name, version, architecture="amd64"):
    return {"Package": name, "Version": version, "Architecture": architecture}


class DatabaseMirror(unittest.TestCase):
    def test_matrix_requires_native_distro_and_explicit_valid_branch(self):
        for suite in db.DISTROS:
            for major in ("18", "19"):
                profile = db.profile("postgresql", major, suite)
                self.assertEqual(profile.suite, suite + "-pgdg")
                self.assertIn(f"postgresql-{major}", profile.packages)
            self.assertTrue(db.profile("mariadb", "12.3", suite).sources)
        with self.assertRaisesRegex(ValueError, "no upstream server DEB"):
            db.profile("mongodb", "8.0", "resolute")
        with self.assertRaises(ValueError):
            db.profile("redis", "8.2", "resolute")
        with self.assertRaises(ValueError):
            db.profile("redis", "8.10", "jammy")
        self.assertEqual(db.profile("redis", "8.10", "resolute").suite, "resolute")
        with self.assertRaises(ValueError):
            db.profile("postgresql", "19", "focal")

    def test_debian_epoch_and_highest_complete_engine_version(self):
        p = db.profile("redis", "8.12", "noble")
        rows = [row(name, "6:8.12.2-1rl1~noble1") for name in p.packages]
        rows.extend(row(name, "6:8.12.10-1rl1~noble1") for name in p.packages)
        rows.extend(row(name, "6:8.12.11-1rl1~noble1") for name in p.packages[:-1])
        rows.extend(row(name, "7:8.2.90-1rl1~noble1") for name in p.packages)
        self.assertEqual([r["Version"] for r in db.select_packages(p, rows)],
                         ["6:8.12.10-1rl1~noble1"] * 3)
        with self.assertRaisesRegex(ValueError, "compatible package candidates"):
            db.select_packages(p, rows[:1])

    def test_required_matching_source_exact_package_revision(self):
        packages = [dict(row("pkg", "1.2-1+suite"), Source="upstream (1.2-5+suite)")]
        sources = [{"Package": "upstream", "Version": "1.2-5+other"},
                   {"Package": "upstream", "Version": "1.2-5+suite"}]
        self.assertEqual(db.source_matches(sources, packages), sources[1:])
        with self.assertRaises(KeyError):
            db.source_matches(sources[:1], packages)

    def test_gated_families_never_reach_download(self):
        with mock.patch.object(db, "download") as download, tempfile.TemporaryDirectory() as tmp:
            for family, major in (("mysql", "8.4"), ("redis", "8.12"), ("mongodb", "9.0")):
                p = db.profile(family, major, "noble")
                with self.assertRaisesRegex(ValueError, "blocked"):
                    db.build(p, Path(tmp))
                with self.assertRaisesRegex(ValueError, "gated"):
                    db.install(p, Path(tmp))
            download.assert_not_called()

    def test_bytes_paths_and_hashes_fail_closed(self):
        with self.assertRaises(ValueError):
            db.safe_path("../unexpected")
        with self.assertRaises(ValueError):
            db.safe_path("https://example.test/other")
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            (folder / "payload").write_text("bytes")
            (folder / "link").symlink_to(folder / "payload")
            with self.assertRaises(ValueError):
                db.digest_file(folder / "link")
            with self.assertRaisesRegex(ValueError, "Unverified"):
                db.index_rows(folder / "payload", "Packages", ("0" * 64, 5))

    def test_existing_database_installation_blocks_fresh_installer(self):
        with mock.patch.object(db, "run") as run:
            run.return_value.stdout = "installed mariadb-server\n"
            with self.assertRaisesRegex(ValueError, "already|installed"):
                db.validate_fresh_host()


if __name__ == "__main__":
    unittest.main()
