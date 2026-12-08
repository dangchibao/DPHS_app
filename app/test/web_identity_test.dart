import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_portal.dart';

class _LoginApi extends CloudApi {
  _LoginApi(super.url, {this.reject = false, this.release});
  final bool reject;
  final Completer<void>? release;
  String? store, device;
  int calls = 0;
  @override
  Future<Map<String, Object?>> loginWeb(
    String username,
    String password,
    String store,
    String device, {
    String? installation,
  }) async {
    this.store = store;
    this.device = device;
    calls++;
    if (release != null) await release!.future;
    if (reject) {
      throw const CloudError(401, 'INVALID_CREDENTIALS', 'Sai thông tin thử');
    }
    token = 'fixture-token';
    return {
      'token': token,
      'user': {'id': 'u1', 'name': 'Thu ngân', 'role': 'cashier'},
      'store_id': store,
      'device_id': device,
      'expires_at': DateTime.now()
          .add(const Duration(hours: 8))
          .toIso8601String(),
    };
  }
}

Finder field(String label) => find.widgetWithText(TextField, label);
const storeLabel = 'Mã cửa hàng';
const deviceLabel = 'Mã trình duyệt';
const endpoint = 'https://fixture.test';

/// Mã cửa hàng/trình duyệt nằm trong "Cài đặt kết nối", không ở màn đăng nhập.
Future<void> setIdentity(
  WidgetTester tester,
  String store,
  String device, {
  String? server,
}) async {
  await tester.tap(find.text('Cài đặt kết nối'));
  await tester.pumpAndSettle();
  if (server != null) await tester.enterText(field('Địa chỉ máy chủ'), server);
  await tester.enterText(field(storeLabel), store);
  await tester.enterText(field(deviceLabel), device);
  await tester.tap(find.text('Xong'));
  await tester.pumpAndSettle();
}

Future<void> submit(WidgetTester tester) async {
  if (field('Tài khoản').evaluate().isNotEmpty &&
      tester.widget<TextField>(field('Tài khoản')).controller!.text.isEmpty) {
    await tester.enterText(field('Tài khoản'), 'admin');
  }
  await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
  await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Đóng màn hình khi đang đăng nhập không lưu ID hoặc giữ token trả về muộn',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final release = Completer<void>();
      final api = _LoginApi(endpoint, release: release);
      await tester.pumpWidget(
        MaterialApp(
          home: WebPortal(initialEndpoint: endpoint, apiFactory: (_) => api),
        ),
      );
      await tester.pumpAndSettle();
      await setIdentity(tester, 's1', 'w1');
      await tester.enterText(field('Tài khoản'), 'admin');
      await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
      await tester.pump();
      expect(api.calls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      release.complete();
      await tester.pumpAndSettle();
      expect(await const FlutterSecureStorage().readAll(), isEmpty);
      expect(api.token, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Đăng nhập trực tiếp lưu cặp ID, mở lại tự điền và vẫn cần mật khẩu',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final first = _LoginApi(endpoint);
      await tester.pumpWidget(
        MaterialApp(
          home: WebPortal(initialEndpoint: endpoint, apiFactory: (_) => first),
        ),
      );
      await tester.pumpAndSettle();
      await setIdentity(tester, 's1', 'w1');
      await submit(tester);
      expect(first.calls, 1);
      const storage = FlutterSecureStorage();
      final values = await storage.readAll();
      expect(values.keys.toSet(), {
        'web_identity:$endpoint',
        'web_user:$endpoint',
      });
      expect(jsonDecode(values['web_identity:$endpoint']!), {
        'store_id': 's1',
        'device_id': 'w1',
      });
      expect(values['web_user:$endpoint'], 'admin');
      await tester.pumpWidget(const SizedBox.shrink());
      final second = _LoginApi(endpoint);
      await tester.pumpWidget(
        MaterialApp(
          home: WebPortal(initialEndpoint: endpoint, apiFactory: (_) => second),
        ),
      );
      await tester.pumpAndSettle();
      // Đã đăng ký: vào thẳng form đăng nhập, tên được nhớ, mật khẩu thì không.
      expect(find.text('Mã mời trình duyệt'), findsNothing);
      expect(
        tester.widget<TextField>(field('Tài khoản')).controller!.text,
        'admin',
      );
      expect(
        tester.widget<TextField>(field('Mật khẩu')).controller!.text,
        isEmpty,
      );
      expect(second.calls, 0);
      await submit(tester);
      expect(second.store, 's1');
      expect(second.device, 'w1');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Cấu hình đã lưu không ghi đè cặp ID người dùng vừa nhập', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'web_store:$endpoint': 'old-store',
      'web_device:$endpoint': 'old-device',
    });
    final api = _LoginApi(endpoint);
    await tester.pumpWidget(
      MaterialApp(
        home: WebPortal(initialEndpoint: '', apiFactory: (_) => api),
      ),
    );
    await tester.pumpAndSettle();
    await setIdentity(
      tester,
      'chosen-store',
      'chosen-device',
      server: endpoint,
    );
    await submit(tester);
    expect(api.store, 'chosen-store');
    expect(api.device, 'chosen-device');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Đọc cấu hình cũ, đăng nhập lỗi không lưu ID mới hoặc thông tin bí mật',
    (tester) async {
      final legacy = {
        'web_store:$endpoint': 's1',
        'web_device:$endpoint': 'w1',
      };
      FlutterSecureStorage.setMockInitialValues(legacy);
      final api = _LoginApi(endpoint, reject: true);
      await tester.pumpWidget(
        MaterialApp(
          home: WebPortal(initialEndpoint: endpoint, apiFactory: (_) => api),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mã mời trình duyệt'), findsNothing);
      await setIdentity(tester, 'not-saved', 'not-saved-device');
      await submit(tester);
      expect(await const FlutterSecureStorage().readAll(), legacy);
      expect(
        tester.widget<TextField>(field('Mật khẩu')).controller!.text,
        isEmpty,
      );
      expect(find.text('Sai thông tin thử'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
