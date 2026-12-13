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
        self.assertIn('https://www.php.net/distributions/', php)
        self.assertIn('php-keyring.gpg', php)
        self.assertIn('gpg --batch --homedir', php)
        self.assertNotIn('packages.sury.org', php)

    def test_publish_jobs_have_explicit_repo_context(self):
        for name in ('sync-docker', 'sync-php'):
            workflow = (ROOT / f'.github/workflows/{name}.yml').read_text()
            self.assertIn('GH_REPO: ${{ github.repository }}', workflow)
            self.assertIn('GH_TOKEN: ${{ github.token }}', workflow)
            self.assertIn('contents: write', workflow)
            self.assertIn('Draft release', workflow)
            self.assertIn('sha256sum -c SHA256SUMS', workflow)

    def test_sync_normalizes_release_asset_names(self):
        for name in ('docker',):
            source = (ROOT / f'scripts/sync/{name}.sh').read_text()
            self.assertIn('package_version="$(dpkg-deb -f "$original" Version)"', source)
            self.assertIn("sed 's/[^A-Za-z0-9.+-]/-/g'", source)
            self.assertIn('safe_name="${package_name}_${safe_version}_${package_arch}.deb"', source)
            self.assertLess(source.index('safe_name='), source.index('sha256sum -- *.deb > SHA256SUMS'))

    def test_php_branches_and_php85_built_in_opcache(self):
        source = (ROOT / 'scripts/sync/php.sh').read_text()
        installer = (ROOT / 'scripts/install/php.sh').read_text()
        workflow = (ROOT / '.github/workflows/sync-php.yml').read_text()
        for minor in ('8.3', '8.4', '8.5'):
            self.assertIn(minor, workflow)
        self.assertIn("['8.3', '8.4', '8.5']", workflow)
        self.assertIn('PHP.net', workflow)
        self.assertIn('PHP_MINOR', source)
        self.assertIn('php-src-$version', source)
        self.assertIn('php-keyring.gpg', source)
        self.assertIn('PHP_MINOR" == 8.5', installer)
        self.assertIn('configure_opts+=(--enable-opcache)', installer)
        self.assertIn('systemctl is-active --quiet "$unit"', installer)
        self.assertNotIn('packages.sury.org', installer)
        self.assertNotIn('packages.sury.org', source)

    def test_php_official_source_has_pinned_signers(self):
        source = (ROOT / 'scripts/sync/php.sh').read_text()
        installer = (ROOT / 'scripts/install/php.sh').read_text()
        for fp in (
            '1198C0117593497A5EC5C199286AF1F9897469DC',
            'AFD8691FDAEDF03BDF6E460563F15A9B715376CA',
            'D95C03BC702BE9515344AE3374E44BC9067701A5',
        ):
            self.assertIn(fp, source)
            self.assertIn(fp, installer)
        self.assertIn('gpg --batch', source)
        self.assertIn('gpg --batch', installer)
        self.assertIn('sha256sum -c SHA256SUMS', installer)
        self.assertIn('source_sha256', source)

    def test_composer_mirror_uses_only_official_upstream(self):
        publisher = (ROOT / 'scripts/sync/composer.sh').read_text()
        workflow = (ROOT / '.github/workflows/sync-composer.yml').read_text()
        catalog = json.loads((ROOT / 'catalog/composer.json').read_text())
        self.assertIn('getcomposer.org/download/$version/composer.phar', publisher)
        self.assertIn('https://getcomposer.org/versions', publisher)
        self.assertIn('sha256sum', publisher)
        self.assertIn('gh attestation verify', publisher)
        self.assertIn('--repo composer/composer', publisher)
        self.assertIn('composer.phar.asc', publisher)
        self.assertIn('release-assets.githubusercontent.com', publisher)
        self.assertIn('Non-signature Composer redirect to GitHub assets blocked', publisher)
        self.assertIn('composer.phar.sha256sum', publisher)
        self.assertNotIn('composer.github.io/installer.sig', publisher)
        self.assertNotIn('getcomposer.org/installer', publisher)
        self.assertEqual(catalog['source'], 'https://getcomposer.org/download/')
        self.assertEqual(catalog['supported_channels'], ['stable', 'lts'])
        self.assertIn('channel: [stable, lts]', workflow)
        self.assertIn('GH_REPO: ${{ github.repository }}', workflow)
        self.assertIn('GH_TOKEN: ${{ github.token }}', workflow)
        self.assertIn('sha256sum -c SHA256SUMS', workflow)
        self.assertIn('workflow_dispatch:', workflow)
        self.assertIn('concurrency:', workflow)
        self.assertIn('contents: write', workflow)
        self.assertIn('actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683', workflow)

    def test_composer_installer_verifies_release_and_protects_existing_install(self):
        installer = (ROOT / 'scripts/install/composer.sh').read_text()
        self.assertIn('COMPOSER_CHANNEL', installer)
        self.assertIn('COMPOSER_VERSION', installer)
        self.assertIn('COMPOSER_PHP_BIN', installer)
        self.assertIn('sha256sum -c SHA256SUMS', installer)
        self.assertIn('UPSTREAM-SHA256SUM', installer)
        self.assertIn('read -r official upstream_file', installer)
        self.assertIn('upstream_file', installer)
        self.assertIn('composer/composer', installer)
        self.assertIn('managed-by: iran-vps-packages composer', installer)
        self.assertIn('Existing $wrapper is not managed', installer)
        self.assertIn('flock -n 9', installer)
        self.assertIn('printf \'exec %q %q "$@"', installer)
        self.assertNotIn('getcomposer.org/installer', installer)
        self.assertNotIn('curl -k', installer)

    def test_workflow_has_minimum_permissions(self):
        for name in ('validate', 'sync-docker', 'sync-php'):
            text = (ROOT / f'.github/workflows/{name}.yml').read_text()
            self.assertIn('workflow_dispatch:', text)
            self.assertIn('permissions:', text)
            self.assertNotIn('pull_request_target:', text)
            self.assertIn('actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683', text)

if __name__ == '__main__':
    unittest.main()
