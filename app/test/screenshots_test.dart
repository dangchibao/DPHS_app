// Chụp ảnh giao diện bằng dữ liệu mẫu trong bộ nhớ để rà soát UI/UX.
// Chỉ chạy khi có: flutter test test/screenshots_test.dart --dart-define=SCREENSHOTS=true
// Ảnh ghi vào build/screenshots (đã bị Git bỏ qua cùng thư mục build).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/auth/permissions.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/shell/workspace.dart';
import 'package:ngoc_thanh_pos/features/web/web_portal.dart';

import 'fixtures.dart';

const enabled = bool.fromEnvironment('SCREENSHOTS');
final frame = GlobalKey();

ThemeData theme() => ThemeData(
  fontFamily: 'NotoSans',
  colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff1763c0)),
  scaffoldBackgroundColor: const Color(0xfff4f7fb),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(),
    filled: true,
    fillColor: Colors.white,
  ),
);

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = await File(f).readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  final root =
      Platform.environment['FLUTTER_ROOT'] ?? r'D:\development\flutter';
  await load('NotoSans', [
    'assets/fonts/NotoSans-Regular.ttf',
    'assets/fonts/NotoSans-Bold.ttf',
  ]);
  await load('MaterialIcons', [
    '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  ]);
}

Future<void> settle(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 10),
    );
  } on FlutterError {
    // Còn animation chạy liên tục (vòng tải): chụp trạng thái hiện tại.
    // ignore: avoid_print
    print('settle timeout');
    await tester.pump(const Duration(seconds: 1));
  }
}

Future<void> shot(WidgetTester tester, String name) async {
  // ignore: avoid_print
  print('shot $name');
  await settle(tester);
  await tester.runAsync(() async {
    final boundary =
        frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/screenshots/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List());
  });
}

void size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget app(Widget home) => RepaintBoundary(
  key: frame,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme(),
    locale: const Locale('vi', 'VN'),
    supportedLocales: const [Locale('vi', 'VN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  ),
);

class _WebApi extends CloudApi {
  _WebApi(this.role) : super('https://fixture.test');
  final String role;
  @override
  Future<Map<String, Object?>> loginWeb(
    String username,
    String password,
    String store,
    String device, {
    String? installation,
  }) async {
    token = 'fixture-token';
    return {
      'token': token,
      'user': {
        'id': 'u1',
        'name': 'Nguyễn Thị Lan',
        'role': role,
        'must_change_password': true,
      },
      'store_id': store,
      'device_id': device,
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
    if (path == '/auth/logout') return {'ok': true};
    throw const CloudError(503, 'FIXTURE', 'Không có dữ liệu mẫu cho mục này.');
  }
}

void main() {
  setUpAll(() async {
    if (enabled) await loadFonts();
  });

  testWidgets('Native: kho, ngăn kéo, POS', skip: !enabled, (tester) async {
    size(tester, 1280, 800);
    final service = await salesFixture();
    addTearDown(service.db.close);
    final s = service.session!;
    service.session = LocalSession(
      userId: s.userId,
      name: s.name,
      role: Role.owner,
      storeId: s.storeId,
      deviceId: s.deviceId,
      expiresAt: s.expiresAt,
      mustChangePassword: true,
    );
    await tester.pumpWidget(app(Workspace(service: service, onLogout: () {})));
    await shot(tester, 'native_pos_1280');
    await tester.tap(find.text('Tồn kho'));
    await shot(tester, 'native_inventory_1280');
    await tester.tap(find.text('Nhập / điều chỉnh'));
    await settle(tester);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      '5',
    );
    await shot(tester, 'native_stock_dialog');
    await tester.tap(find.text('Đóng'));
    await settle(tester);
    await tester.tap(find.text('Chức năng'));
    await shot(tester, 'native_drawer_1280');
    await tester.scrollUntilVisible(
      find.text('Dashboard · báo cáo'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(Drawer),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Dashboard · báo cáo'));
    await shot(tester, 'native_reports_1280');
    await tester.tap(find.byTooltip('Chọn ngày').first);
    await shot(tester, 'native_reports_datepicker');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Native: POS mobile', skip: !enabled, (tester) async {
    size(tester, 390, 844);
    final service = await salesFixture();
    addTearDown(service.db.close);
    await tester.pumpWidget(app(Workspace(service: service, onLogout: () {})));
    await shot(tester, 'native_pos_390');
    await tester.tap(find.byTooltip('Chức năng'));
    await shot(tester, 'native_drawer_390');
    await tester.pumpWidget(const SizedBox());
  });

  for (final (role, w, h) in [
    ('owner', 1280.0, 800.0),
    ('accountant', 390.0, 844.0),
  ]) {
    testWidgets('Web: $role ${w.toInt()}', skip: !enabled, (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      size(tester, w, h);
      final api = _WebApi(role);
      await tester.pumpWidget(
        app(
          WebPortal(
            initialEndpoint: 'https://fixture.test',
            apiFactory: (_) => api,
          ),
        ),
      );
      await settle(tester);
      await shot(tester, 'web_login_${w.toInt()}');
      Finder field(String label) => find.widgetWithText(TextField, label);
      await tester.enterText(field('ID cửa hàng (tự điền sau đăng ký)'), 's1');
      await tester.enterText(field('ID trình duyệt đã được duyệt'), 'w1');
      await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
      await tester.scrollUntilVisible(
        find.text('Đăng nhập online'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Đăng nhập online'));
      await shot(tester, 'web_${role}_${w.toInt()}');
      if (w < 1000) {
        await tester.tap(find.byIcon(Icons.menu));
        await shot(tester, 'web_${role}_drawer_${w.toInt()}');
        await tester.tap(find.text('Đổi mật khẩu').last);
        await settle(tester);
      }
      await tester.tap(find.byTooltip('Đăng xuất'));
      await shot(tester, 'web_${role}_logout_${w.toInt()}');
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
