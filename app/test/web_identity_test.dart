import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_portal.dart';

const _stores = [
  {'id': 's1', 'code': 'NT-CN01', 'name': 'Chi nhánh 1'},
  {'id': 's2', 'code': 'NT-CN02', 'name': 'Chi nhánh 2'},
];

/// Giả lập máy chủ: một hoặc hai cửa hàng, tự nhận trình duyệt.
class _LoginApi extends CloudApi {
  _LoginApi(super.url, {this.reject = false, this.release, this.stores = 1});
  final bool reject;
  final Completer<void>? release;
  final int stores;
  final requested = <String?>[];
  String? device;
  int calls = 0;
  @override
  Future<Map<String, Object?>> loginWeb(
    String username,
    String password,
    String? store,
    String? device, {
    String? installation,
  }) async {
    requested.add(store);
    this.device = device;
    calls++;
    if (release != null) await release!.future;
    if (reject) {
      throw const CloudError(401, 'INVALID_CREDENTIALS', 'Sai thông tin thử');
    }
    final mine = _stores.take(stores).toList();
    final pick =
        mine.where((s) => s['id'] == store).firstOrNull ??
        (mine.length == 1 ? mine.first : null);
    if (pick == null) return {'choose_store': mine};
    token = 'fixture-token';
    return {
      'token': token,
      'user': {'id': 'u1', 'name': 'Thu ngân', 'role': 'cashier'},
      'store_id': pick['id'],
      'device_id': 'web-auto',
      'store': pick,
      'expires_at': DateTime.now()
          .add(const Duration(hours: 8))
          .toIso8601String(),
    };
  }
}

Finder field(String label) => find.widgetWithText(TextField, label);
const userLabel = 'Email hoặc tên đăng nhập';
const endpoint = 'https://fixture.test';

Future<void> submit(WidgetTester tester, {String user = 'chu@example.com'}) async {
  if (tester.widget<TextField>(field(userLabel)).controller!.text.isEmpty) {
    await tester.enterText(field(userLabel), user);
  }
  await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
  await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, CloudApi api) async {
  await tester.pumpWidget(
    MaterialApp(
      home: WebPortal(initialEndpoint: endpoint, apiFactory: (_) => api),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Màn đăng nhập chỉ có tài khoản và mật khẩu', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = _LoginApi(endpoint);
    await open(tester, api);
    expect(field(userLabel), findsOneWidget);
    expect(field('Mật khẩu'), findsOneWidget);
    expect(find.text('Mã cửa hàng'), findsNothing);
    expect(find.text('Mã trình duyệt'), findsNothing);
    expect(find.text('Mã mời trình duyệt'), findsNothing);
    await submit(tester);
    expect(api.calls, 1);
    expect(api.device, isNull, reason: 'Máy chủ tự nhận trình duyệt');
    expect(find.text('Tổng quan'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Đóng màn hình khi đang đăng nhập không lưu gì hoặc giữ token trả về muộn',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final release = Completer<void>();
      final api = _LoginApi(endpoint, release: release);
      await open(tester, api);
      await tester.enterText(field(userLabel), 'admin');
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
    'Làm nhiều cửa hàng: chọn một lần, lần sau tự vào; Đổi cửa hàng hỏi lại',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final first = _LoginApi(endpoint, stores: 2);
      await open(tester, first);
      await tester.enterText(field(userLabel), 'Chu@Example.com');
      await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
      // Thanh tiến trình chạy trong lúc chờ chọn nên không "settle" được.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Chọn cửa hàng làm việc'), findsOneWidget);
      await tester.tap(find.text('Chi nhánh 2'));
      await tester.pumpAndSettle();
      expect(first.requested, [null, 's2']);
      final values = await const FlutterSecureStorage().readAll();
      expect(values['web_user:$endpoint'], 'Chu@Example.com');
      expect(
        jsonDecode(values['web_last_store:$endpoint:chu@example.com']!)['id'],
        's2',
      );
      // Không lưu mật khẩu hoặc token.
      expect(
        values.values.any(
          (v) => v.contains('fixture-password') || v.contains('fixture-token'),
        ),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());

      final second = _LoginApi(endpoint, stores: 2);
      await open(tester, second);
      expect(
        tester.widget<TextField>(field(userLabel)).controller!.text,
        'Chu@Example.com',
      );
      expect(find.text('Cửa hàng: Chi nhánh 2'), findsOneWidget);
      await tester.tap(find.text('Đổi cửa hàng'));
      await tester.pumpAndSettle();
      expect(find.text('Cửa hàng: Chi nhánh 2'), findsNothing);
      await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Chọn cửa hàng làm việc'), findsOneWidget);
      await tester.tap(find.text('Chi nhánh 1'));
      await tester.pumpAndSettle();
      expect(second.requested, [null, 's1']);
      await tester.pumpWidget(const SizedBox.shrink());

      final third = _LoginApi(endpoint, stores: 2);
      await open(tester, third);
      await submit(tester);
      expect(third.requested, ['s1']);
      expect(find.text('Chọn cửa hàng làm việc'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Đăng nhập sai báo lỗi, xóa mật khẩu, không lưu gì', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final api = _LoginApi(endpoint, reject: true);
    await open(tester, api);
    await submit(tester);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
    expect(
      tester.widget<TextField>(field('Mật khẩu')).controller!.text,
      isEmpty,
    );
    expect(find.text('Sai thông tin thử'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
