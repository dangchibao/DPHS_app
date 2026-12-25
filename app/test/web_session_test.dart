import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/app_version.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/core/auth/permissions.dart';
import 'package:ngoc_thanh_pos/features/web/web_session.dart';
import 'package:ngoc_thanh_pos/features/web/web_portal.dart';

Map<String, Object?> response(DateTime now) => {
  'user': {'id': 'u1', 'name': 'Chủ', 'role': 'owner'},
  'store_id': 's1',
  'device_id': 'w1',
  'expires_at': now.add(const Duration(hours: 8)).toIso8601String(),
};
void main() {
  test(
    'Kết thúc phiên chưa xác nhận nhắc đối chiếu mà không lưu dữ liệu khách',
    () {
      final api = CloudApi('https://fixture.test')..token = 'qa';
      final session = WebSession(api);
      addTearDown(api.close);
      addTearDown(session.dispose);
      session.accept(response(DateTime.now().toUtc()));
      session.checkoutUnconfirmed = true;
      session.invalidate('Hết phiên.');
      expect(session.message, contains('kiểm tra Hóa đơn'));
      expect(session.checkoutUnconfirmed, isFalse);
      expect(session.user, isNull);
      expect(session.active, isFalse);
    },
  );

  test('Logout cũ trả 401 muộn không được xóa phiên Web mới', () async {
    final reply = Completer<http.Response>();
    final started = Completer<void>();
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient((request) {
        expect(request.url.path, '/auth/logout');
        expect(request.headers['Authorization'], 'Bearer old-fixture');
        started.complete();
        return reply.future;
      }),
    );
    final now = DateTime.utc(2026, 11, 29);
    final session = WebSession(api, clock: () => now);
    addTearDown(() {
      session.dispose();
      api.close();
    });
    api.token = 'old-fixture';
    session.accept(response(now));
    final logout = session.logout();
    await started.future;
    api.token = 'new-fixture';
    session.accept(response(now));
    reply.complete(http.Response(jsonEncode({'error': 'Expired'}), 401));
    await logout;
    expect(session.active, isTrue);
    expect(api.token, 'new-fixture');
    expect(session.can(Permission.reports), isTrue);
  });
  test('Phiên Web xóa quyền và dữ liệu khi thu hồi, đổi role, mất mạng hoặc hết hạn', () async {
    final now = DateTime.utc(2026, 11, 17);
    for (final mode in ['revoked', 'role', 'offline', 'expired']) {
      final api = CloudApi(
        'https://fixture.test',
        client: MockClient((request) async {
          if (mode == 'offline') throw http.ClientException('offline');
          if (mode == 'revoked') {
            return http.Response(
              jsonEncode({'error': 'Thu hồi', 'code': 'UNAUTHENTICATED'}),
              401,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response(
            jsonEncode({
              'device_kind': 'web',
              'user_id': 'u1',
              'role': 'cashier',
              'store_id': 's1',
              'device_id': 'w1',
            }),
            200,
          );
        }),
      );
      var clock = now;
      final session = WebSession(api, clock: () => clock);
      api.token = 'fixture-token';
      session.accept(response(now));
      expect(session.can(Permission.reports), isTrue);
      if (mode == 'expired') clock = now.add(const Duration(hours: 9));
      await session.verify();
      if (mode == 'offline') {
        // Chớp mạng ngắn không đóng phiên; mất liên tục đủ số lần mới đóng.
        expect(session.active, isTrue, reason: 'lần 1');
        await session.verify();
        expect(session.active, isTrue, reason: 'lần 2');
        await session.verify();
      }
      expect(session.active, isFalse, reason: mode);
      expect(session.user, isNull);
      expect(api.token, isNull);
      session.dispose();
      api.close();
    }
  });
  test('Máy chủ bận hoặc chạm hạn mức không đóng phiên ngay, bị từ chối quyền thì đóng', () async {
    final now = DateTime.utc(2026, 11, 17);
    for (final (status, body, closes) in [
      (503, '{"error":"Hạn mức","code":"CLOUD_LIMIT"}', false),
      (429, '{"error":"Bận","code":"BUSY"}', false),
      (200, '<html>', false),
      (403, '{"error":"Sai phạm vi","code":"TOKEN_SCOPE"}', true),
    ]) {
      final api = CloudApi(
        'https://fixture.test',
        client: MockClient(
          (_) async => http.Response(
            body,
            status,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      )..token = 'fixture-token';
      final session = WebSession(api, clock: () => now)..accept(response(now));
      await session.verify();
      expect(session.active, !closes, reason: '$status lần 1');
      if (!closes) {
        await session.verify();
        expect(session.active, isTrue, reason: '$status lần 2');
        await session.verify();
        expect(session.active, isFalse, reason: '$status lần 3');
      }
      session.dispose();
      api.close();
    }
  });
  test('Đăng xuất Web xóa dữ liệu ngay cả khi server không trả lời', () async {
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient(
        (request) async => throw http.ClientException('offline'),
      ),
    );
    final now = DateTime.utc(2026, 11, 17),
        session = WebSession(api, clock: () => DateTime.utc(2026, 11, 17));
    api.token = 'fixture-token';
    session.accept(response(now));
    final pending = session.logout();
    expect(session.user, isNull);
    expect(api.token, isNull);
    await pending;
    session.dispose();
    api.close();
  });
  test('Đăng nhập Web dùng challenge/KDF, không gọi login native hoặc lưu sync token', () async {
    final paths = <String>[];
    final now = DateTime.utc(2026, 11, 17);
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/auth/challenge') {
          return http.Response(
            jsonEncode({
              'salt': 'a' * 64,
              'algorithm': 'PBKDF2-SHA256',
              'iterations': 600000,
            }),
            200,
          );
        }
        final body = jsonDecode(request.body) as Map;
        expect(body['credential'], matches(RegExp(r'^[a-f0-9]{64}$')));
        expect(body.containsKey('password'), isFalse);
        expect(body['installation_id'], 'browser-fixture');
        return http.Response(
          jsonEncode({...response(now), 'token': 'b' * 64}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.close);
    await api.loginWeb(
      'admin',
      'fixture-password-only',
      's1',
      'w1',
      installation: 'browser-fixture',
    );
    expect(paths, ['/auth/challenge', '/auth/web/login']);
    expect(api.token, 'b' * 64);
  });
  testWidgets(
    'Đăng nhập Web mobile hiển thị cấu hình thật, không có POS offline',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: WebPortal()));
      await tester.pumpAndSettle();
      expect(find.text('Đồng phục Ngọc Thanh'), findsOneWidget);
      // Chỉ hỏi tài khoản + mật khẩu; cấu hình máy chủ để riêng.
      expect(find.text('Email hoặc tên đăng nhập'), findsOneWidget);
      expect(find.text('Mã mời trình duyệt'), findsNothing);
      expect(find.text('Địa chỉ máy chủ'), findsNothing);
      expect(find.text('Mã cửa hàng'), findsNothing);
      expect(find.text('Cài đặt kết nối'), findsNothing);
      await tester.tap(find.text('Hỗ trợ nâng cao'));
      await tester.pumpAndSettle();
      expect(find.text('Phiên bản Web $appVersion'), findsOneWidget);
      await tester.ensureVisible(find.text('Cài đặt kết nối'));
      await tester.tap(find.text('Cài đặt kết nối'));
      await tester.pumpAndSettle();
      expect(find.text('Địa chỉ máy chủ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final restorable in [true, false]) {
    testWidgets(
      'Tải lại trang ${restorable ? 'khôi phục phiên bằng cookie, không hỏi lại mật khẩu' : 'không có phiên thì hiện màn đăng nhập'}',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        FlutterSecureStorage.setMockInitialValues({});
        final paths = <String>[];
        const json = {'content-type': 'application/json; charset=utf-8'};
        await tester.pumpWidget(
          MaterialApp(
            home: WebPortal(
              initialEndpoint: 'https://fixture.test',
              restoreOnStart: true,
              apiFactory: (url) => CloudApi(
                url,
                client: MockClient((request) async {
                  paths.add(request.url.path);
                  if (request.url.path == '/auth/web/restore' && restorable) {
                    expect(
                      request.headers.containsKey('Authorization'),
                      isFalse,
                    );
                    return http.Response(
                      jsonEncode({
                        ...response(DateTime.now()),
                        'token': 'c' * 64,
                      }),
                      200,
                      headers: json,
                    );
                  }
                  final restore = request.url.path == '/auth/web/restore';
                  return http.Response(
                    jsonEncode({'error': 'Không có', 'code': 'NO_RESTORE'}),
                    restore ? 401 : 503,
                    headers: json,
                  );
                }),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(paths.first, '/auth/web/restore');
        if (restorable) {
          expect(find.text('Đăng nhập'), findsNothing);
          expect(
            find.text('Tổng quan'),
            findsWidgets,
            reason: tester
                .widgetList<Text>(find.byType(Text))
                .map((w) => w.data)
                .join(' | '),
          );
        } else {
          expect(find.text('Email hoặc tên đăng nhập'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
