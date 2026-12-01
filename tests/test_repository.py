import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

class RepositoryTests(unittest.TestCase):
    def test_catalogs_are_valid_and_known_status(self):
        files = list((ROOT / 'catalog').glob('*.json'))
        self.assertGreaterEqual(len(files), 10)
        for item in files:
            obj = json.loads(item.read_text())
            self.assertEqual(obj['id'], item.stem)
            self.assertIn(obj['status'], ('mirror-beta', 'ubuntu-repo', 'planned', 'external'))
            self.assertTrue(obj['source'].startswith('https://'))

    def test_docs_have_farsi_and_english(self):
        main = (ROOT / 'README.md').read_text()
        self.assertIn('## فارسی', main)
        self.assertIn('## English', main)
        self.assertIn('mohammadhejazirad/iran-vps-packages', main)
        self.assertTrue((ROOT / 'docs/fa/installation.md').is_file())
        self.assertTrue((ROOT / 'docs/en/installation.md').is_file())

    def test_script_security_conventions(self):
        scripts = list((ROOT / 'scripts').rglob('*.sh'))
        self.assertGreaterEqual(len(scripts), 5)
        for script in scripts:
            text = script.read_text()
            self.assertTrue(text.startswith('#!/usr/bin/env bash'), script)
            self.assertIn('set -Eeuo pipefail', text, script)
            self.assertNotIn('trusted=yes', text, script)
            self.assertNotIn('curl -k', text, script)

    def test_supported_package_set(self):
        docker = (ROOT / 'scripts/sync/docker.sh').read_text()
        for p in ('docker-ce', 'docker-ce-cli', 'containerd.io', 'docker-buildx-plugin', 'docker-compose-plugin'):
            self.assertIn(p, docker)
        php = (ROOT / 'scripts/sync/php.sh').read_text()
        self.assertIn('15058500A0235D97F5D10063B188E2B695BD4743', php)
        self.assertIn('packages.sury.org/php', php)

    def test_publish_jobs_have_explicit_repo_context(self):
        for name in ('sync-docker', 'sync-php'):
            workflow = (ROOT / f'.github/workflows/{name}.yml').read_text()
            self.assertIn('GH_REPO: ${{ github.repository }}', workflow)
            self.assertIn('GH_TOKEN: ${{ github.token }}', workflow)
            self.assertIn('contents: write', workflow)
            self.assertIn('Draft release', workflow)
            self.assertIn('sha256sum -c SHA256SUMS', workflow)

    def test_sync_normalizes_release_asset_names(self):
        for name in ('docker', 'php'):
            source = (ROOT / f'scripts/sync/{name}.sh').read_text()
            self.assertIn('package_version="$(dpkg-deb -f "$original" Version)"', source)
            self.assertIn("sed 's/[^A-Za-z0-9.+-]/-/g'", source)
            self.assertIn('safe_name="${package_name}_${safe_version}_${package_arch}.deb"', source)
            self.assertLess(source.index('safe_name='), source.index('sha256sum -- *.deb > SHA256SUMS'))

    def test_php_opcache_package_follows_php_version(self):
        php = (ROOT / 'scripts/sync/php.sh').read_text()
        self.assertIn('if [[ "$PHP_MINOR" == "8.4" ]]; then', php)
        self.assertIn('packages+=("php8.4-opcache")', php)
        self.assertNotIn('"php${PHP_MINOR}-opcache"', php)

    def test_workflow_has_minimum_permissions(self):
        for name in ('validate', 'sync-docker', 'sync-php'):
            text = (ROOT / f'.github/workflows/{name}.yml').read_text()
            self.assertIn('workflow_dispatch:', text)
            self.assertIn('permissions:', text)
            self.assertNotIn('pull_request_target:', text)
            self.assertIn('actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683', text)

if __name__ == '__main__':
    unittest.main()
