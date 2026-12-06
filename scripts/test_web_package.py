"""Exercise the real PowerShell packager in isolated disposable repositories."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SHELL = shutil.which('pwsh')


@unittest.skipUnless(SHELL, 'PowerShell 7 is required for the Windows packaging tool')
class WebPackageTests(unittest.TestCase):
    def run_package(self, origin, *, expected='https://staging.example.test', channel='staging', allowed=False):
        with tempfile.TemporaryDirectory(prefix='nt-web-package-') as name:
            repo = Path(name).resolve()
            self.assertEqual(repo.parent, Path(tempfile.gettempdir()).resolve())
            for folder in ['scripts', 'app/build/web', 'api', 'docs/operations', 'artifacts/releases']:
                (repo / folder).mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / 'scripts/package-web-preview.ps1', repo / 'scripts/package-web-preview.ps1')
            (repo / 'app/pubspec.yaml').write_text('version: 0.7.0+7\n', encoding='utf-8')
            (repo / 'app/build/web/version.json').write_text(json.dumps({'version':'0.7.0','build_number':'7'}), encoding='utf-8')
            (repo / 'app/build/web/main.dart.js').write_text(json.dumps(origin), encoding='utf-8')
            for doc in ['release-and-cloud-setup.md', 'staging-access.md']:
                (repo / 'docs/operations' / doc).write_text('Isolated QA fixture', encoding='utf-8')
            if expected is not None:
                (repo / 'api/wrangler.staging.local.jsonc').write_text(json.dumps({'vars':{'ALLOWED_ORIGIN':expected}}), encoding='utf-8')
            target = repo / f'artifacts/releases/ngoc-thanh-web-0.7.0-{channel}.zip'
            target.write_bytes(b'old-release-must-survive-rejection')
            sidecar = Path(str(target) + '.sha256')
            sidecar.write_text('old-sidecar', encoding='utf-8')
            result = subprocess.run([SHELL, '-NoProfile', '-NonInteractive', '-File', str(repo / 'scripts/package-web-preview.ps1'), '-Channel', channel], capture_output=True, timeout=60)
            if allowed:
                self.assertEqual(result.returncode, 0, result.stderr.decode(errors='replace'))
                with zipfile.ZipFile(target) as archive:
                    self.assertIn('main.dart.js', archive.namelist())
                    self.assertIn('release-files.sha256.json', archive.namelist())
            else:
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(target.read_bytes(), b'old-release-must-survive-rejection')
                self.assertEqual(sidecar.read_text(encoding='utf-8'), 'old-sidecar')
                self.assertFalse(list(target.parent.glob('web-*')))

    def test_localhost_build_cannot_replace_staging(self):
        self.run_package('http://127.0.0.1:8793')

    def test_missing_staging_configuration_is_rejected(self):
        self.run_package('https://staging.example.test', expected=None)

    def test_insecure_staging_origin_is_rejected(self):
        self.run_package('http://staging.example.test', expected='http://staging.example.test')

    def test_matching_https_staging_build_is_packaged(self):
        self.run_package('https://staging.example.test', allowed=True)

    def test_local_preview_still_works_without_staging_configuration(self):
        self.run_package('http://127.0.0.1:8793', expected=None, channel='preview', allowed=True)


if __name__ == '__main__':
    unittest.main()
