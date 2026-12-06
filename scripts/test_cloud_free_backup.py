from contextlib import redirect_stdout
import datetime as dt
import io
import json
import os
from pathlib import Path
import tempfile
import sys
import time
import unittest
from unittest.mock import patch

import cloud_backup as backup
import free_d1_backup as free
import test_cloud_backup as fixtures
import verify_free_backup as restore


class FreeLocalBackupTests(unittest.TestCase):
    def setUp(self):
        self.fixture = fixtures.CloudBackupTests()
        self.fixture.setUp()
        self.addCleanup(self.fixture.tearDown)
        self.folder = self.fixture.folder
        self.destination = self.folder / 'backups'
        self.database = '12345678-1234-1234-1234-123456789abc'
        self.config = self.folder / 'config.json'
        self.config.write_text(json.dumps({'account_id': 'a' * 32, 'd1_databases': [
            {'binding': 'DB', 'database_id': self.database}]}), encoding='utf-8')
        self.public = self.folder / 'public.asc'
        self.public.write_text('fixture-public-key', encoding='utf-8')
        self.calls = []

    def export(self, args, **kwargs):
        self.calls.append(args)
        self.assertIn('export', args)
        self.assertNotIn('aws', args)
        self.assertNotIn('r2', args)
        Path(args[args.index('--output') + 1]).write_bytes(self.fixture.sql.read_bytes())
        return b''

    def encrypt(self, source, target, *_):
        # Actual GPG roundtrip is separately exercised by test_cloud_backup and
        # the owner-key drill. This isolates file commit and failure semantics.
        self.assertTrue(source.exists())
        target.write_bytes(b'fixture-encrypted-content')

    def run_backup(self, **kwargs):
        return free.run(self.config, self.destination, self.public, 'A' * 40,
                        execute=True, **kwargs)

    def run_cli(self):
        report = self.folder / 'status.json'
        output = io.StringIO()
        args = ['free_d1_backup.py', '--config', str(self.config), '--destination', str(self.destination),
                '--public-key', str(self.public), '--fingerprint', 'A' * 40,
                '--execute-cloud', '--report', str(report)]
        with patch.object(sys, 'argv', args), redirect_stdout(output):
            code = free.main()
        return code, json.loads(report.read_text(encoding='utf-8')), output.getvalue()

    def test_export_error_reports_safe_step_and_time_without_sensitive_details(self):
        secret = 'fixture-private-sql-and-key-never-log'
        with patch.object(backup, 'command', side_effect=RuntimeError(secret)):
            code, result, output = self.run_cli()
        self.assertEqual(code, 1)
        self.assertEqual(result['failed_step'], 'export')
        self.assertEqual(result['error_type'], 'RuntimeError')
        stamp = dt.datetime.fromisoformat(result['failed_at'])
        self.assertEqual(stamp.utcoffset(), dt.timedelta(0))
        self.assertNotIn(secret, output)
        self.assertNotIn(secret, json.dumps(result))
        self.assertEqual(list((self.destination / self.database).iterdir()), [])

    def test_encrypt_error_reports_its_step_and_keeps_old_ciphertext(self):
        folder = self.destination / self.database
        folder.mkdir(parents=True)
        old = folder / 'old.gpg'
        old.write_bytes(b'old-safe-ciphertext')
        with patch.object(backup, 'command', side_effect=self.export), patch.object(backup, 'encrypt', side_effect=RuntimeError('fixture-secret')):
            code, result, output = self.run_cli()
        self.assertEqual(code, 1)
        self.assertEqual(result['failed_step'], 'encrypt')
        self.assertNotIn('fixture-secret', output)
        self.assertEqual(list(folder.iterdir()), [old])
        self.assertEqual(old.read_bytes(), b'old-safe-ciphertext')

    def test_unknown_error_step_is_not_echoed(self):
        for step in ['fixture-secret', {'fixture-secret': True}]:
            with self.subTest(step_type=type(step).__name__):
                error = RuntimeError('fixture-secret')
                error.backup_step = step
                with patch.object(free, 'run', side_effect=error):
                    code, result, output = self.run_cli()
                self.assertEqual(code, 1)
                self.assertEqual(result['failed_step'], 'unknown')
                self.assertNotIn('fixture-secret', output)

    def test_preparation_failure_is_reported_without_export(self):
        self.config.write_text('not valid json', encoding='utf-8')
        with patch.object(backup, 'command') as command:
            code, result, _ = self.run_cli()
            command.assert_not_called()
        self.assertEqual(code, 1)
        self.assertEqual(result['failed_step'], 'prepare')

    def test_file_and_sidecar_write_failures_keep_old_backup_and_never_complete(self):
        folder = self.destination / self.database
        folder.mkdir(parents=True)
        old = folder / 'old.gpg'
        old.write_bytes(b'old-safe-ciphertext')
        original_open = Path.open
        for step, failed_mode, suffix in [('persist', 'xb', '.gpg'), ('sidecar', 'x', '.sha256')]:
            with self.subTest(step=step):
                def fail_write(path, mode='r', *args, **kwargs):
                    if path.parent == folder and mode == failed_mode and path.suffix == suffix:
                        raise OSError('fixture-secret-disk-error')
                    return original_open(path, mode, *args, **kwargs)
                with patch.object(backup, 'command', side_effect=self.export), patch.object(backup, 'encrypt', side_effect=self.encrypt), patch.object(Path, 'open', new=fail_write):
                    code, result, output = self.run_cli()
                self.assertEqual(code, 1)
                self.assertEqual(result['failed_step'], step)
                self.assertNotIn('fixture-secret', output)
                self.assertEqual(old.read_bytes(), b'old-safe-ciphertext')
                self.assertEqual(list(folder.glob('*.sha256')), [])
                self.assertFalse((folder / '.backup.lock').exists())

    def test_no_export_without_explicit_execute(self):
        with patch.object(backup, 'command') as command:
            with self.assertRaises(ValueError):
                free.run(self.config, self.destination, self.public, 'A' * 40)
            command.assert_not_called()
        self.assertFalse(self.destination.exists())

    def test_export_restore_encrypt_readback_and_completion_marker_no_plaintext(self):
        with patch.object(backup, 'command', side_effect=self.export), patch.object(backup, 'encrypt', side_effect=self.encrypt):
            result = self.run_backup()
        self.assertEqual(result['status'], 'success')
        self.assertEqual(result['schema_version'], 30)
        self.assertFalse(result['r2_used'])
        self.assertEqual(len(self.calls), 1)
        encrypted = Path(result['encrypted_file'])
        self.assertEqual(backup.digest(encrypted), Path(str(encrypted) + '.sha256').read_text().strip())
        self.assertEqual({p.name for p in encrypted.parent.iterdir()}, {encrypted.name, encrypted.name + '.sha256'})

    def test_budget_preserves_old_backup_and_blocks_export(self):
        folder = self.destination / self.database
        folder.mkdir(parents=True)
        old = folder / 'old.gpg'
        old.write_bytes(b'old-ciphertext')
        with patch.object(backup, 'command') as command:
            with self.assertRaises(ValueError):
                self.run_backup(budget=1)
            command.assert_not_called()
        self.assertEqual(old.read_bytes(), b'old-ciphertext')

    def test_existing_lock_is_preserved_and_blocks_overlap(self):
        folder = self.destination / self.database
        folder.mkdir(parents=True)
        lock = folder / '.backup.lock'
        lock.write_bytes(b'other-run')
        with patch.object(backup, 'command') as command:
            with self.assertRaises(FileExistsError) as raised:
                self.run_backup()
            command.assert_not_called()
        self.assertEqual(raised.exception.backup_step, 'lock')
        self.assertEqual(lock.read_bytes(), b'other-run')

    def test_abandoned_lock_is_set_aside_once_and_backup_proceeds(self):
        folder = self.destination / self.database
        folder.mkdir(parents=True)
        lock = folder / '.backup.lock'
        lock.write_bytes(b'')
        old = time.time() - free.STALE_LOCK_SECONDS - 60
        os.utime(lock, (old, old))
        with patch.object(backup, 'command', side_effect=self.export), patch.object(
                backup, 'encrypt', side_effect=self.encrypt):
            result = self.run_backup()
        self.assertEqual(result['status'], 'success')
        self.assertFalse(lock.exists())
        # The abandoned lock is kept for the owner, never deleted.
        self.assertEqual(len(list(folder.glob('.backup.lock.stale-*'))), 1)

    def test_corrupt_export_never_gets_completion_marker(self):
        self.fixture.sql.write_text('not valid sql', encoding='utf-8')
        with patch.object(backup, 'command', side_effect=self.export), patch.object(backup, 'encrypt') as encrypt:
            with self.assertRaises(Exception):
                self.run_backup()
            encrypt.assert_not_called()
        self.assertEqual(list((self.destination / self.database).iterdir()), [])

    def test_encrypt_failure_removes_only_own_temporary_files(self):
        folder = self.destination / self.database
        folder.mkdir(parents=True)
        old = folder / 'old.gpg'
        old.write_bytes(b'old')
        with patch.object(backup, 'command', side_effect=self.export), patch.object(backup, 'encrypt', side_effect=RuntimeError('fixture')):
            with self.assertRaises(RuntimeError):
                self.run_backup()
        self.assertEqual(list(folder.iterdir()), [old])

    def test_readback_failure_never_marks_backup_complete(self):
        original_digest = backup.digest
        def digest(path):
            if path.parent == self.destination / self.database:
                return 'wrong-checksum'
            return original_digest(path)
        with patch.object(backup, 'command', side_effect=self.export), patch.object(backup, 'encrypt', side_effect=self.encrypt), patch.object(backup, 'digest', side_effect=digest):
            with self.assertRaises(ValueError) as raised:
                self.run_backup()
        folder = self.destination / self.database
        self.assertEqual(raised.exception.backup_step, 'readback')
        self.assertEqual(len(list(folder.glob('*.gpg'))), 1)
        self.assertEqual(list(folder.glob('*.sha256')), [])
        self.assertFalse((folder / '.backup.lock').exists())

    def test_repo_destination_and_invalid_config_never_export(self):
        with patch.object(backup, 'command') as command:
            with self.assertRaises(ValueError):
                free.run(self.config, backup.ROOT / 'artifacts/not-allowed', self.public, 'A' * 40, execute=True)
            self.config.write_text('{"d1_databases": []}', encoding='utf-8')
            with self.assertRaises(ValueError):
                self.run_backup()
            command.assert_not_called()

    def test_restore_drill_requires_passphrase_without_invoking_gpg(self):
        with patch.object(backup, 'command') as command:
            with self.assertRaises(ValueError):
                restore.verify(self.folder / 'missing.json', self.folder / 'private.asc', None)
            command.assert_not_called()

    def test_restore_drill_rejects_failed_backup_before_accessing_private_key(self):
        report = self.folder / 'report.json'
        report.write_text('{"status":"failed"}', encoding='utf-8')
        with patch.object(backup, 'command') as command:
            with self.assertRaises(ValueError):
                restore.verify(report, self.folder / 'private.asc', 'fixture-password')
            command.assert_not_called()

    def test_restore_drill_rejects_tampered_ciphertext_before_accessing_private_key(self):
        cipher = self.folder / 'backup.gpg'
        cipher.write_bytes(b'tampered')
        report = self.folder / 'report.json'
        report.write_text(json.dumps({'status': 'success', 'mode': 'local_encrypted_no_r2',
                                     'encrypted_file': str(cipher), 'ciphertext_sha256': 'a' * 64}), encoding='utf-8')
        with patch.object(backup, 'command') as command:
            with self.assertRaises(ValueError):
                restore.verify(report, self.folder / 'private.asc', 'fixture-password')
            command.assert_not_called()


if __name__ == '__main__':
    unittest.main()
