import hashlib
import pathlib
import subprocess
import tempfile
import unittest


class ChecksumTests(unittest.TestCase):
    def test_sha256sum_accepts_untouched_payload(self):
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp)
            payload = root / 'package.deb'
            payload.write_bytes(b'a fabricated test payload, not a real deb')
            digest = hashlib.sha256(payload.read_bytes()).hexdigest()
            (root / 'SHA256SUMS').write_text(f'{digest}  package.deb\n')
            result = subprocess.run(['sha256sum', '-c', 'SHA256SUMS'], cwd=root,
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 0)

    def test_sha256sum_rejects_tampering(self):
        with tempfile.TemporaryDirectory() as temp:
            root = pathlib.Path(temp)
            payload = root / 'package.deb'
            payload.write_bytes(b'original')
            digest = hashlib.sha256(payload.read_bytes()).hexdigest()
            (root / 'SHA256SUMS').write_text(f'{digest}  package.deb\n')
            payload.write_bytes(b'modified')
            result = subprocess.run(['sha256sum', '-c', 'SHA256SUMS'], cwd=root,
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('FAILED', result.stdout + result.stderr)

    def test_release_tag_patterns(self):
        import re
        docker = r'^docker-noble-amd64-[A-Za-z0-9._-]+$'
        php = r'^php8(4|5)-noble-amd64-[A-Za-z0-9._-]+$'
        self.assertRegex('docker-noble-amd64-5_29.2.0-aa1b2c3d4e5f', docker)
        self.assertRegex('php84-noble-amd64-8.4.28-3-deadbeefab12', php)
        self.assertNotRegex('docker-noble-amd64-../tmp', docker)
        self.assertNotRegex('php84-noble-amd64-/etc/passwd', php)


if __name__ == '__main__':
    unittest.main()
