import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngoc_thanh_pos/core/backup/restore_journal.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory folder;
  late File source;
  late File pending;
  late File old;
  late File journal;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('nt-restore-journal-QA-');
    source = File(p.join(folder.path, 'live.sqlite'));
    pending = File('${source.path}.restore-pending');
    old = File('${source.path}.before-restore-QA');
    journal = File('${source.path}.restore-journal.json');
  });

  tearDown(() async {
    final resolved = await folder.resolveSymbolicLinks();
    expect(
      p.dirname(resolved),
      await Directory.systemTemp.resolveSymbolicLinks(),
    );
    expect(p.basename(resolved), startsWith('nt-restore-journal-QA-'));
    await Directory(resolved).delete(recursive: true);
  });

  void writeDatabase(File file, String marker) {
    final db = sqlite3.open(file.path);
    try {
      db.execute('CREATE TABLE checkpoint(value TEXT NOT NULL)');
      db.execute('INSERT INTO checkpoint VALUES (?)', [marker]);
    } finally {
      db.close();
    }
  }

  String readDatabase(File file) {
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      expect(db.select('PRAGMA integrity_check').single.values.single, 'ok');
      return db.select('SELECT value FROM checkpoint').single['value']
          as String;
    } finally {
      db.close();
    }
  }

  Future<void> writeJournal({String? checksum, String? pendingPath}) async {
    await journal.writeAsString(
      jsonEncode({
        'pending': pendingPath ?? pending.path,
        'old': old.path,
        'checksum':
            checksum ?? sha256.convert(await pending.readAsBytes()).toString(),
      }),
      flush: true,
    );
  }

  for (final stage in ['before_rename', 'after_old_rename', 'after_install']) {
    test('Tiếp tục restore tại $stage và gọi lại không đổi dữ liệu', () async {
      writeDatabase(source, 'original');
      writeDatabase(pending, 'restored');
      await writeJournal();
      if (stage != 'before_rename') await source.rename(old.path);
      if (stage == 'after_install') await pending.rename(source.path);

      await recoverRestore(source.path);
      expect(readDatabase(source), 'restored');
      expect(readDatabase(old), 'original');
      expect(await pending.exists(), isFalse);
      expect(await journal.exists(), isFalse);
      final installed = await source.readAsBytes();
      await recoverRestore(source.path);
      expect(await source.readAsBytes(), orderedEquals(installed));
      expect(readDatabase(old), 'original');
    });
  }

  test('Thiếu pending và source thì lấy lại bản hiện trạng', () async {
    writeDatabase(pending, 'restored');
    await writeJournal();
    await pending.delete();
    writeDatabase(old, 'original');

    await recoverRestore(source.path);
    expect(readDatabase(source), 'original');
    expect(await old.exists(), isFalse);
    expect(await journal.exists(), isFalse);
  });

  test(
    'DB đã cài vẫn hợp lệ nhưng khác checksum thì giữ journal và old',
    () async {
      writeDatabase(source, 'original');
      writeDatabase(pending, 'restored');
      await writeJournal();
      await source.rename(old.path);
      await pending.rename(source.path);
      final db = sqlite3.open(source.path);
      try {
        db.execute("UPDATE checkpoint SET value='changed after install'");
      } finally {
        db.close();
      }
      expect(readDatabase(source), 'changed after install');
      final before = await source.readAsBytes();
      final original = await old.readAsBytes();
      final intent = await journal.readAsBytes();

      await expectLater(
        recoverRestore(source.path),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('checksum'),
          ),
        ),
      );
      expect(await source.readAsBytes(), orderedEquals(before));
      expect(await old.readAsBytes(), orderedEquals(original));
      expect(await journal.readAsBytes(), orderedEquals(intent));
      expect(await pending.exists(), isFalse);
    },
  );

  test('Cả source, pending và old cùng tồn tại thì không tự chọn DB', () async {
    writeDatabase(source, 'unexpected');
    writeDatabase(pending, 'restored');
    writeDatabase(old, 'original');
    await writeJournal();
    final before = {
      for (final file in [source, pending, old, journal])
        file.path: await file.readAsBytes(),
    };

    await expectLater(recoverRestore(source.path), throwsStateError);
    for (final entry in before.entries) {
      expect(await File(entry.key).readAsBytes(), orderedEquals(entry.value));
    }
  });

  test('Checksum sai giữ nguyên hiện trạng, pending và journal', () async {
    writeDatabase(source, 'original');
    writeDatabase(pending, 'restored');
    await writeJournal(checksum: List.filled(64, '0').join());
    final before = await source.readAsBytes();
    final replacement = await pending.readAsBytes();

    await expectLater(recoverRestore(source.path), throwsStateError);
    expect(await source.readAsBytes(), orderedEquals(before));
    expect(await pending.readAsBytes(), orderedEquals(replacement));
    expect(await old.exists(), isFalse);
    expect(await journal.exists(), isTrue);
  });

  test('Journal trỏ ra ngoài thư mục bị chặn trước đổi tên', () async {
    writeDatabase(source, 'original');
    writeDatabase(pending, 'restored');
    await writeJournal(
      pendingPath: p.join(folder.parent.path, 'outside-QA.sqlite'),
    );

    await expectLater(recoverRestore(source.path), throwsStateError);
    expect(readDatabase(source), 'original');
    expect(readDatabase(pending), 'restored');
    expect(await old.exists(), isFalse);
    expect(await journal.exists(), isTrue);
  });

  test(
    'Source lỗi sau đổi tên giữ journal và bản hiện trạng để kiểm tra',
    () async {
      writeDatabase(old, 'original');
      await source.writeAsString('not a SQLite database');
      await writeJournal(
        checksum: sha256.convert(await source.readAsBytes()).toString(),
      );
      final broken = await source.readAsBytes();

      await expectLater(recoverRestore(source.path), throwsA(anything));
      expect(await source.readAsBytes(), orderedEquals(broken));
      expect(readDatabase(old), 'original');
      expect(await journal.exists(), isTrue);
    },
  );

  test('Không còn source, pending hoặc old thì không xóa journal', () async {
    await writeJournal(checksum: List.filled(64, '0').join());
    await expectLater(recoverRestore(source.path), throwsStateError);
    expect(await source.exists(), isFalse);
    expect(await journal.exists(), isTrue);
  });
}
