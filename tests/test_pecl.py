import io
import json
import pathlib
import tarfile
import unittest
from importlib.util import module_from_spec, spec_from_file_location

ROOT = pathlib.Path(__file__).resolve().parents[1]
spec = spec_from_file_location("ivps_pecl_sync", ROOT / "scripts/sync/pecl.py")
pecl = module_from_spec(spec)
spec.loader.exec_module(pecl)


def archive(files):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode="w:gz") as tar:
        for path, content in files.items():
            body = content.encode()
            item = tarfile.TarInfo(path)
            item.size = len(body)
            tar.addfile(item, io.BytesIO(body))
    return stream.getvalue()


META = """<?xml version="1.0"?>
<package xmlns="http://pear.php.net/dtd/package-2.0">
  <name>redis</name><version><release>6.3.0</release></version>
  <dependencies><required><php><min>7.4.0</min></php></required></dependencies>
</package>"""


class PeclExtensionTests(unittest.TestCase):
    def test_curated_allowlist_and_priority(self):
        obj = json.loads((ROOT / "data/php-extensions.json").read_text())
        self.assertEqual(obj["schema"], 1)
        self.assertEqual(obj["php_branches"], ["8.3", "8.4", "8.5"])
        for name in ("redis", "mongodb", "imagick", "apcu", "igbinary",
                     "msgpack", "memcached", "xdebug", "amqp", "yaml"):
            self.assertIn(name, obj["extensions"])
            self.assertIn(obj["extensions"][name]["kind"], ("extension", "zend"))
        self.assertEqual(obj["extensions"]["grpc"]["tier"], "experimental")
        self.assertEqual(obj["extensions"]["xdebug"]["tier"], "development")

    def test_package_xml_and_member_validation(self):
        raw = archive({
            "package.xml": META,
            "redis-6.3.0/config.m4": "PHP_ARG_ENABLE(redis, yes, yes, no)",
            "redis-6.3.0/redis.c": "/* test file */",
        })
        result = pecl.validate_archive(raw, "redis", "6.3.0")
        self.assertEqual(result["php_min"], "7.4.0")
        self.assertEqual(result["version"], "6.3.0")
        with self.assertRaises(ValueError):
            pecl.validate_archive(raw, "redis", "6.3.1")

    def test_traversal_and_link_payloads_are_rejected(self):
        raw = archive({
            "package.xml": META,
            "redis-6.3.0/config.m4": "test",
            "../danger": "malicious",
        })
        with self.assertRaises(ValueError):
            pecl.validate_archive(raw, "redis", "6.3.0")

    def test_pecl_apis_must_use_https(self):
        with self.assertRaises(ValueError):
            pecl.fetch("http://pecl.php.net/get/redis-6.3.0.tgz", 1024)
        with self.assertRaises(ValueError):
            pecl.fetch("https://evil.example/get/redis.tgz", 1024)

    def test_php_installer_preserves_active_owned_extensions_on_patch(self):
        php = (ROOT / "scripts/install/php.sh").read_text()
        self.assertIn("20-ivps-*.ini", php)
        self.assertIn("Extension $ext_name fails on PHP patch", php)
        manager = (ROOT / "scripts/install/php-extension.sh").read_text()
        for value in ("--with-php-config", "runuser -u nobody", "sha256sum -c SHA256SUMS",
                      "extension_loaded", "--restart-fpm"):
            self.assertIn(value, manager)
        self.assertNotIn("curl -k", manager)


if __name__ == "__main__":
    unittest.main()
