import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_portal.dart';

class _Api extends CloudApi {
  _Api(this.role) : super('https://fixture.test');
  final String role;
  bool loggedOut = false;
  @override
  Future<Map<String, Object?>> loginWeb(
    String username,
    String password,
    String? store,
    String? device, {
    String? installation,
  }) async {
    token = 'fixture-token';
    return {
      'token': token,
      'user': {
        'id': 'u1',
        'name': 'Người thử',
        'role': role,
        'must_change_password': true,
      },
      'store_id': store ?? 's1',
      'device_id': device ?? 'w1',
      'expires_at': DateTime.now()
          .add(const Duration(hours: 8))
          .toIso8601String(),
    };
  }

  @override
  Future<Map<String, Object?>> send(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    if (path == '/auth/logout') {
      loggedOut = true;
      return {'ok': true};
    }
    // Trang con không cần dữ liệu trong test menu.
    throw const CloudError(503, 'FIXTURE', 'Dữ liệu thử không có.');
  }
}

Future<_Api> _login(WidgetTester tester, String role) async {
  FlutterSecureStorage.setMockInitialValues({});
  // Menu chủ cửa hàng dài; danh sách cuộn chỉ dựng phần đang thấy.
  tester.view.physicalSize = const Size(1280, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = _Api(role);
  await tester.pumpWidget(
    MaterialApp(
      home: WebPortal(
        initialEndpoint: 'https://fixture.test',
        apiFactory: (_) => api,
      ),
    ),
  );
  await tester.pumpAndSettle();
  Finder field(String label) => find.widgetWithText(TextField, label);
  await tester.enterText(field('Email hoặc tên đăng nhập'), 'nguoi.thu');
  await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
  await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('Phiên hết hạn đóng cả hộp thoại đang mở trên quầy', (t) async {
    final api = await _login(t, 'cashier');
    await t.tap(find.text('Gợi ý size').first);
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    api.onUnauthorized!();
    await t.pumpAndSettle();
    expect(find.textContaining('Phiên online hết hạn'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byTooltip('Tài khoản'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Hướng dẫn nhanh trên điện thoại đổi theo trang và giữ nguyên quầy',
    (t) async {
      await _login(t, 'cashier');
      t.view.physicalSize = const Size(320, 640);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Hướng dẫn nhanh'));
      await t.pumpAndSettle();
      expect(find.textContaining('Tìm hoặc quét mã hàng'), findsOneWidget);
      expect(find.textContaining('đừng thu tiền lần nữa'), findsOneWidget);
      await t.tap(find.text('Đã hiểu'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hóa đơn').last);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Hướng dẫn nhanh'));
      await t.pumpAndSettle();
      expect(find.textContaining('In / PDF nếu cần'), findsOneWidget);
      expect(find.textContaining('Tìm hoặc quét mã hàng'), findsNothing);
      await t.tap(find.text('Đã hiểu'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Hướng dẫn kho cho kế toán chỉ có thao tác tra cứu', (t) async {
    await _login(t, 'accountant');
    await t.tap(find.text('HÀNG HÓA'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kho hàng').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Hướng dẫn'));
    await t.pumpAndSettle();
    expect(find.textContaining('Lọc các mặt hàng đã hết'), findsOneWidget);
    expect(find.textContaining('chọn Điều chỉnh kho'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Menu Web nhóm theo quyền kế toán, nhắc đổi mật khẩu', (
    tester,
  ) async {
    final api = await _login(tester, 'accountant');
    await tester.tap(find.text('HÀNG HÓA'));
    await tester.pumpAndSettle();
    for (final visible in [
      'Tổng quan',
      'BÁN HÀNG',
      'Báo cáo',
      'Kho hàng',
      'Công nợ',
      'May riêng',
      'HÀNG HÓA',
      'Lương',
    ]) {
      expect(find.text(visible), findsWidgets, reason: visible);
    }
    for (final hidden in [
      'Sản phẩm',
      'Nhân viên',
      'Cửa hàng và máy',
      'Giới hạn sử dụng',
      'Nhật ký hoạt động',
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    expect(find.textContaining('mật khẩu ban đầu'), findsOneWidget);
    await tester.tap(find.text('Đổi ngay'));
    await tester.pumpAndSettle();
    // Đang ở trang đổi mật khẩu thì không nhắc lại.
    expect(find.textContaining('mật khẩu ban đầu'), findsNothing);

    await logout(tester);
    expect(find.text('Đăng xuất?'), findsOneWidget);
    await tester.tap(find.text('Ở lại'));
    await tester.pumpAndSettle();
    expect(api.loggedOut, false);
    expect(find.text('Lương'), findsWidgets);

    await logout(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(api.loggedOut, true);
    expect(find.widgetWithText(FilledButton, 'Đăng nhập'), findsOneWidget);
    // Tên đăng nhập được nhớ, mật khẩu thì không.
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'Email hoặc tên đăng nhập'),
          )
          .controller!
          .text,
      'nguoi.thu',
    );
  });

  testWidgets('Chuyển trang thì bỏ thông báo cũ để không che nút', (t) async {
    await _login(t, 'owner');
    final page = t.element(find.text('Kho hàng').first);
    ScaffoldMessenger.of(page)
      ..showSnackBar(const SnackBar(content: Text('Đã lưu kiểm kê.')))
      ..showSnackBar(const SnackBar(content: Text('Thông báo sau')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Đã lưu kiểm kê.'), findsOneWidget);
    await t.tap(find.text('Kho hàng').first);
    await t.pump();
    await t.pump();
    expect(find.byType(SnackBar), findsNothing);
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
  testWidgets('Chủ thấy đủ nhóm hệ thống, ẩn nhắc nhở được', (tester) async {
    await _login(tester, 'owner');
    expect(find.text('Nhân viên'), findsNothing);
    for (final group in ['HÀNG HÓA', 'QUẢN LÝ', 'CÀI ĐẶT']) {
      await tester.tap(find.text(group));
      await tester.pumpAndSettle();
    }
    for (final visible in [
      'Sản phẩm',
      'Nhân viên',
      'Cửa hàng và máy',
      'Nhật ký hoạt động',
      'Giới hạn sử dụng',
      'Cài đặt'.toUpperCase(),
    ]) {
      expect(find.text(visible), findsWidgets, reason: visible);
    }
    await tester.tap(find.byTooltip('Ẩn'));
    await tester.pumpAndSettle();
    expect(find.textContaining('mật khẩu ban đầu'), findsNothing);
    await tester.tap(find.text('Nhân viên').first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Nhân viên'),
      ),
      findsOneWidget,
    );
    await logout(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
  });
}

/// Mở menu tài khoản rồi chọn Đăng xuất.
Future<void> logout(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Tài khoản'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Đăng xuất').last);
  await tester.pumpAndSettle();
}
