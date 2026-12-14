// Mở/nâng SQLite thật: máy CI Windows chậm có lúc vượt 30 giây mặc định.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ngoc_thanh_pos/core/auth/permissions.dart';
import 'package:ngoc_thanh_pos/core/database/database.dart';
import 'package:ngoc_thanh_pos/core/database/open_database_native.dart';
import 'package:ngoc_thanh_pos/core/local_service.dart';
import 'package:ngoc_thanh_pos/core/providers.dart';

class _TemporaryPaths extends PathProviderPlatform {
  _TemporaryPaths(this.folder);
  final Directory folder;
  @override
  Future<String> getApplicationSupportPath() async => folder.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const installation = 'native-startup-QA-installation-0001';
  final installationHash = sha256.convert(utf8.encode(installation)).toString();
  late Directory folder;
  late PathProviderPlatform originalPaths;
  late ProviderContainer container;
  LocalService? opened;

  setUp(() async {
    if ((Platform.environment['BOOTSTRAP_PASSWORD'] ?? '').isNotEmpty) {
      throw StateError(
        'Startup QA cần chạy không có BOOTSTRAP_PASSWORD trong môi trường.',
      );
    }
    folder = await Directory.systemTemp.createTemp('nt-native-startup-');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TemporaryPaths(folder);
    FlutterSecureStorage.setMockInitialValues({
      'installation_id': installation,
    });
    container = ProviderContainer();
    opened = null;
  });

  tearDown(() async {
    final service = opened;
    if (service != null) {
      service.backupScheduler?.dispose();
      await service.db.close();
    }
    container.dispose();
    PathProviderPlatform.instance = originalPaths;
    FlutterSecureStorage.setMockInitialValues({});
    final resolvedFolder = await folder.resolveSymbolicLinks();
    expect(
      p.dirname(resolvedFolder),
      await Directory.systemTemp.resolveSymbolicLinks(),
    );
    expect(p.basename(resolvedFolder), startsWith('nt-native-startup-'));
    await Directory(resolvedFolder).delete(recursive: true);
  });

  Future<LocalService> start() async {
    final service = await container.read(localServiceProvider.future);
    opened = service;
    expect(service.db.filePath, p.join(folder.path, 'ngoc_thanh.sqlite'));
    return service;
  }

  Future<void> seedEnrolled(String boundInstallation) async {
    final db = AppDatabase(
      NativeDatabase(File(p.join(folder.path, 'ngoc_thanh.sqlite'))),
    );
    try {
      await db.execute(
        "INSERT INTO stores VALUES ('qa-store','NT-CN02','Chi nhánh startup QA',1,'2026-11-24')",
      );
      await db.execute(
        "INSERT INTO devices(id,store_id,code,name,status,created_at) VALUES ('qa-device','qa-store','Q2','Máy startup QA','approved','2026-11-24')",
      );
      for (final entry in {
        'identity_store': 'qa-store',
        'identity_device': 'qa-device',
        'cloud_url': 'http://127.0.0.1:1',
        'enrolled': '1',
        'installation_hash': boundInstallation,
      }.entries) {
        await db.execute('INSERT INTO local_settings VALUES (?,?)', [
          entry.key,
          entry.value,
        ]);
      }
    } finally {
      await db.close();
    }
  }

  for (final ambiguous in [false, true]) {
    test(
      'Startup chặn journal ${ambiguous ? 'mơ hồ' : 'sai checksum'}, retry không kẹt khóa',
      () async {
        await seedEnrolled(installationHash);
        final source = File(p.join(folder.path, 'ngoc_thanh.sqlite'));
        final prepared = AppDatabase(NativeDatabase(source));
        try {
          await prepared.execute(
            "INSERT INTO local_settings VALUES ('restore_blocked','1')",
          );
          await prepared.execute(
            "INSERT INTO local_settings VALUES ('restore_reason','restore')",
          );
        } finally {
          await prepared.close();
        }
        final intended = await source.readAsBytes();
        final old = await source.copy('${source.path}.before-restore-QA');
        final pending = File('${source.path}.restore-pending');
        if (ambiguous) await source.copy(pending.path);
        final changed = AppDatabase(NativeDatabase(source));
        try {
          await changed.execute("UPDATE stores SET name='Nội dung khác QA'");
        } finally {
          await changed.close();
        }
        final journal = File('${source.path}.restore-journal.json');
        await journal.writeAsString(
          jsonEncode({
            'pending': pending.path,
            'old': old.path,
            'checksum': sha256.convert(intended).toString(),
          }),
          flush: true,
        );
        final preserved = {
          for (final file in [source, old, journal, if (ambiguous) pending])
            file.path: await file.readAsBytes(),
        };

        await expectLater(
          container.read(localServiceProvider.future),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains(ambiguous ? 'không rõ ràng' : 'checksum'),
            ),
          ),
        );
        expect(opened, isNull);
        for (final entry in preserved.entries) {
          expect(
            await File(entry.key).readAsBytes(),
            orderedEquals(entry.value),
          );
        }

        // Chỉ sửa fixture QA để chứng minh nhánh lỗi đã nhả khóa mở DB.
        if (ambiguous) await pending.delete();
        await source.writeAsBytes(intended, flush: true);
        container.invalidate(localServiceProvider);
        final service = await start();
        expect(await service.initialized, isTrue);
        expect(service.storeId, 'qa-store');
        expect(service.deviceId, 'qa-device');
        expect(service.restoreBlocked, isTrue);
        expect(service.session, isNull);
        expect(() => service.require(Permission.sell), throwsStateError);
        expect(await service.db.rows('SELECT id FROM outbox'), isEmpty);
        expect(
          await service.db.rows('SELECT id FROM stock_movements'),
          isEmpty,
        );
        expect(await service.db.rows('PRAGMA foreign_key_check'), isEmpty);
        expect(await journal.exists(), isFalse);
        expect(await old.readAsBytes(), orderedEquals(intended));
      },
    );
  }

  test('Khóa DB chặn tiến trình khác và chỉ nhả sau khi đóng hoặc hoàn tất restore', () async {
    final packageConfig = File('.dart_tool/package_config.json').absolute;
    final packages =
        jsonDecode(await packageConfig.readAsString())['packages']
            as List<dynamic>;
    final flutterPackage = packages.singleWhere((e) => e['name'] == 'flutter');
    final flutterRoot = Directory.fromUri(
      packageConfig.uri.resolve(flutterPackage['rootUri'] as String),
    ).parent.parent;
    final dart = p.join(
      flutterRoot.path,
      'bin',
      'cache',
      'dart-sdk',
      'bin',
      Platform.isWindows ? 'dart.exe' : 'dart',
    );
    final script = File(p.join(folder.path, 'hold_lock.dart'));
    await script.writeAsString('''
import 'dart:io';
Future<void> main(List<String> args) async {
  final lock = await File(args.first).open(mode: FileMode.append);
  try {
    try {
      await lock.lock(FileLock.exclusive);
    } on FileSystemException {
      exitCode = 73;
      return;
    }
    stdout.writeln('ready');
    if (args.length == 1) await stdin.first;
    await lock.unlock();
  } finally {
    await lock.close();
  }
}
''');
    final database = File(p.join(folder.path, 'ngoc_thanh.sqlite'));
    Future<void> expectLockAvailable(bool available) async {
      final probe = await Process.start(dart, [
        script.path,
        '${database.path}.lock',
        'probe',
      ]);
      final output = probe.stdout.transform(utf8.decoder).join();
      final errors = probe.stderr.transform(utf8.decoder).join();
      try {
        expect(
          await probe.exitCode.timeout(const Duration(seconds: 10)),
          available ? 0 : 73,
        );
        expect((await output).trim(), available ? 'ready' : '');
        expect(await errors, isEmpty);
      } finally {
        probe.kill();
        await probe.exitCode.timeout(const Duration(seconds: 10));
        await output;
        await errors;
      }
    }

    final child = await Process.start(dart, [
      script.path,
      '${database.path}.lock',
    ]);
    final errors = child.stderr.transform(utf8.decoder).join();
    try {
      expect(
        await child.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first
            .timeout(const Duration(seconds: 15)),
        'ready',
      );
      await expectLater(
        container.read(localServiceProvider.future),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('cửa sổ khác'),
          ),
        ),
      );
      expect(await database.exists(), isFalse);
      child.stdin.writeln('release');
      await child.stdin.close();
      expect(await child.exitCode.timeout(const Duration(seconds: 10)), 0);
      expect(await errors, isEmpty);
      container.invalidate(localServiceProvider);
      final service = await start();
      expect(await service.initialized, isFalse);
      expect(await database.exists(), isTrue);
      expect(await service.db.rows('PRAGMA quick_check'), [
        {'quick_check': 'ok'},
      ]);
      await expectLockAvailable(false);
      await service.db.close(releaseLock: false);
      expect(service.db.isClosed, isTrue);
      await expectLockAvailable(false);
      await service.db.releaseFileLock();
      await service.db.releaseFileLock();
      await expectLockAvailable(true);

      final reopened = await openAppDatabase();
      try {
        expect(await reopened.rows('PRAGMA quick_check'), [
          {'quick_check': 'ok'},
        ]);
        await expectLockAvailable(false);
      } finally {
        await reopened.close();
      }
      await reopened.close();
      await expectLockAvailable(true);
    } finally {
      child.kill();
      await child.exitCode.timeout(const Duration(seconds: 10));
      await errors;
    }
  });

  test(
    'Máy trống không tự seed tài khoản hoặc đăng nhập khi thiếu bootstrap env',
    () async {
      final service = await start();
      expect(await service.initialized, isFalse);
      expect(service.session, isNull);
      expect(await service.db.rows('SELECT id FROM users'), isEmpty);
      expect(await service.db.rows('SELECT id FROM stock_movements'), isEmpty);
      expect(
        (await service.db.rows('PRAGMA user_version')).single['user_version'],
        30,
      );
    },
  );

  test(
    'Khởi động giữ nguyên chi nhánh, thiết bị và endpoint đã đăng ký',
    () async {
      await seedEnrolled(installationHash);
      final service = await start();
      expect(await service.initialized, isTrue);
      expect(service.storeId, 'qa-store');
      expect(service.deviceId, 'qa-device');
      expect(service.syncEngine!.api.baseUrl, 'http://127.0.0.1:1');
      expect(service.restoreBlocked, isFalse);
      expect(service.session, isNull);
      expect(await service.db.rows('SELECT id FROM users'), isEmpty);
      expect(await service.db.rows('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test('Database khác danh tính bị chặn và không ghi đè hash máy cũ', () async {
    const previousHash = 'previous-QA-installation-hash';
    await seedEnrolled(previousHash);
    final service = await start();
    expect(service.restoreBlocked, isTrue);
    expect(service.installationHash, installationHash);
    final settings = {
      for (final row in await service.db.rows(
        'SELECT key,value FROM local_settings',
      ))
        row['key']: row['value'],
    };
    expect(settings['installation_hash'], previousHash);
    expect(settings['restore_blocked'], '1');
    expect(settings['restore_reason'], 'identity');
    expect(service.session, isNull);
    service.session = LocalSession(
      userId: 'qa-owner',
      name: 'Chủ QA',
      role: Role.owner,
      storeId: service.storeId,
      deviceId: service.deviceId,
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );
    expect(
      () => service.require(Permission.sell),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('đối soát'),
        ),
      ),
    );
    expect(await service.db.rows('SELECT id FROM stock_movements'), isEmpty);
  });
}
