"""Run the local launcher with fake tools; never start Flutter or a database."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SHELL = shutil.which('pwsh')


@unittest.skipUnless(SHELL, 'PowerShell 7 is required')
class DevLauncherTests(unittest.TestCase):
    def launch(self, existing, password, *, expected_success=True, runs=1, target='chrome', api_url=None, capture_run=False, capture_cleanup=False, fail_flutter='', missing_app=False):
        with tempfile.TemporaryDirectory(prefix='nt-dev-launcher-') as name:
            repo = Path(name)
            for folder in ['scripts', 'api/node_modules', 'app']:
                if folder == 'app' and missing_app:
                    continue
                (repo / folder).mkdir(parents=True)
            shutil.copyfile(ROOT / 'scripts/dev.ps1', repo / 'scripts/dev.ps1')
            vars_target = repo / 'api/.dev.vars'
            if existing is not None:
                vars_target.write_text(existing, encoding='utf-8')
            (repo / 'fake-flutter.ps1').write_text('''
if ($args[0] -eq 'run') {
  ConvertTo-Json -InputObject @($args) -Compress | Set-Content (Join-Path $PSScriptRoot 'flutter-run.json')
}
$global:LASTEXITCODE = 0
if (($args[0] -eq 'pub' -and $env:NT_FAIL_FLUTTER -eq 'pub') -or
    ($args[0] -eq 'run' -and $env:NT_FAIL_FLUTTER -eq 'run')) { $global:LASTEXITCODE = 1 }
''', encoding='utf-8')
            (repo / 'runner.ps1').write_text('''
function Get-Command { [pscustomobject]@{Source = (Join-Path $PSScriptRoot 'fake-flutter.ps1')} }
function npm.cmd { $global:LASTEXITCODE = 0 }
function Start-Process {
  Set-Content (Join-Path $PSScriptRoot 'api-started') 'fixture-only'
  [pscustomobject]@{HasExited = ($env:NT_CAPTURE_CLEANUP -ne '1'); Id = 314159}
}
function taskkill {
  ConvertTo-Json -InputObject @($args) -Compress | Set-Content (Join-Path $PSScriptRoot 'api-stopped.json')
  $global:LASTEXITCODE = 0
}
& (Join-Path $PSScriptRoot 'scripts/dev.ps1') -Target $env:NT_TEST_TARGET
''', encoding='utf-8')
            env = os.environ.copy()
            env['BOOTSTRAP_PASSWORD'] = password
            env['NT_TEST_TARGET'] = target
            env['NT_CAPTURE_CLEANUP'] = '1' if capture_cleanup else '0'
            env['NT_FAIL_FLUTTER'] = fail_flutter
            env.pop('API_BASE_URL', None)
            if api_url is not None:
                env['API_BASE_URL'] = api_url
            for _ in range(runs):
                result = subprocess.run([SHELL, '-NoProfile', '-NonInteractive', '-File', str(repo / 'runner.ps1')], env=env, capture_output=True, timeout=30)
                if expected_success:
                    self.assertEqual(result.returncode, 0, result.stderr.decode(errors='replace'))
                else:
                    self.assertNotEqual(result.returncode, 0)
                    if password:
                        self.assertNotIn(password.encode(), result.stdout + result.stderr)
            self.assertFalse(list((repo / 'api').glob('.dev.vars-*.tmp')))
            if capture_run:
                return json.loads((repo / 'flutter-run.json').read_text(encoding='utf-8-sig'))
            if capture_cleanup:
                self.assertTrue((repo / 'api-started').exists())
                stopped = repo / 'api-stopped.json'
                self.assertTrue(stopped.exists(), 'API process was started but not cleaned up')
                return json.loads(stopped.read_text(encoding='utf-8-sig'))
            return vars_target.read_text(encoding='utf-8') if vars_target.exists() else None

    def test_preserves_existing_secrets_and_comments(self):
        before = '# Keep this configuration\nSESSION_SECRET=fixture-session-only\nOTHER_BINDING=fixture-only\n'
        after = self.launch(before, 'fixture-new-password')
        self.assertIn(before, after)
        self.assertIn('fixture-new-password', after)

    def test_replaces_previous_multiline_password_without_leaving_tail(self):
        before = 'BOOTSTRAP_PASSWORD="old\npassword" # old\nSESSION_SECRET=fixture-only\n'
        after = self.launch(before, 'fixture-new-password')
        self.assertNotIn('old', after)
        self.assertNotIn('password"', after)
        self.assertIn('SESSION_SECRET=fixture-only', after)
        self.assertEqual(after.count('BOOTSTRAP_PASSWORD='), 1)

    def test_no_password_leaves_existing_file_untouched(self):
        before = '# Keep\nSESSION_SECRET=fixture-only\n'
        self.assertEqual(self.launch(before, ''), before)

    def test_new_file_quotes_password_with_hash_and_spaces(self):
        self.assertIn("BOOTSTRAP_PASSWORD='fixture # password'", self.launch(None, 'fixture # password'))

    def test_repeated_launch_keeps_one_password_assignment(self):
        after = self.launch('SESSION_SECRET=fixture-only', 'fixture-password', runs=2)
        self.assertEqual(after.count('BOOTSTRAP_PASSWORD='), 1)
        self.assertIn('SESSION_SECRET=fixture-only\n', after)

    def test_single_quote_uses_literal_backtick_delimiter(self):
        self.assertIn("BOOTSTRAP_PASSWORD=`fixture' # password`", self.launch(None, "fixture' # password"))

    def test_unrepresentable_password_fails_without_changing_file(self):
        before = 'SESSION_SECRET=fixture-only\n'
        self.assertEqual(self.launch(before, "fixture'`\"\\n", expected_success=False), before)

    def test_password_like_text_inside_another_multiline_binding_is_preserved(self):
        before = 'OTHER_BINDING="fixture\nBOOTSTRAP_PASSWORD=keep-this-text\nend"\n'
        self.assertIn(before, self.launch(before, 'fixture-password'))

    def test_chrome_receives_default_local_api_endpoint(self):
        args = self.launch(None, '', capture_run=True)
        self.assertIn('API_URL=http://localhost:8787', args)
        self.assertIn('--dart-define', args)
        self.assertIn('--web-port', args)
        self.assertIn('8080', args)
        self.assertIn('--web-hostname', args)
        self.assertEqual(args[args.index('--web-hostname') + 1], 'localhost')

    def test_web_server_receives_configured_api_endpoint(self):
        args = self.launch(None, '', target='web-server', api_url='https://fixture.example.test', capture_run=True)
        self.assertIn('API_URL=https://fixture.example.test', args)
        self.assertIn('web-server', args)

    def test_windows_keeps_native_launch_arguments(self):
        args = self.launch(None, '', target='windows', capture_run=True)
        self.assertEqual(args, ['run', '-d', 'windows'])

    def test_normal_exit_stops_only_the_started_api_process_tree(self):
        self.assertEqual(self.launch(None, '', capture_cleanup=True), ['/PID', 314159, '/T', '/F'])

    def test_flutter_dependency_failure_still_stops_api(self):
        self.assertEqual(self.launch(None, '', capture_cleanup=True, fail_flutter='pub', expected_success=False), ['/PID', 314159, '/T', '/F'])

    def test_flutter_run_failure_still_stops_api(self):
        self.assertEqual(self.launch(None, '', capture_cleanup=True, fail_flutter='run', expected_success=False), ['/PID', 314159, '/T', '/F'])

    def test_missing_app_directory_still_stops_api(self):
        self.assertEqual(self.launch(None, '', capture_cleanup=True, missing_app=True, expected_success=False), ['/PID', 314159, '/T', '/F'])


if __name__ == '__main__':
    unittest.main()
