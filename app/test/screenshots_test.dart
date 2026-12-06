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
import 'package:ngoc_thanh_pos/core/ui/app_theme.dart';
import 'package:ngoc_thanh_pos/features/shell/workspace.dart';
import 'package:ngoc_thanh_pos/features/web/web_portal.dart';

import 'fixtures.dart';

const enabled = bool.fromEnvironment('SCREENSHOTS');
final frame = GlobalKey();

ThemeData theme() => buildAppTheme();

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
  static String vn(DateTime d) => d
      .toUtc()
      .add(const Duration(hours: 7))
      .toIso8601String()
      .substring(0, 10);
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

  Map<String, Object?> day(DateTime d, int i) {
    final revenue = 1500000 + (i * 370000) % 2200000;
    final cost = (revenue * 0.62).round();
    return {
      'store_id': 's1',
      'day': vn(d),
      'school_year': '2026–2027',
      'school_id': '',
      'metrics': {
        'revenue': '$revenue',
        'cost': '$cost',
        'quantity': '${3 + i % 5}',
        'payment_in': '$revenue',
        'payment_out': '0',
        'invoices': '${2 + i % 4}',
        'p|p1|revenue': '${(revenue * 0.6).round()}',
        'p|p1|cost': '${(cost * 0.6).round()}',
        'p|p1|quantity': '3',
        'p|p2|revenue': '${(revenue * 0.4).round()}',
        'p|p2|cost': '${(cost * 0.4).round()}',
        'p|p2|quantity': '2',
        'label|p|p1': 'Áo sơ mi trắng học sinh',
        'label|p|p2': 'Quần tây xanh than',
      },
    };
  }

  @override
  Future<Map<String, Object?>> send(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    final route = path.split('?').first;
    final stores = [
      {'id': 's1', 'code': 'NT-CN01', 'name': 'Cửa hàng Ngọc Thanh'},
    ];
    final now = DateTime.now();
    switch (route) {
      case '/auth/logout':
        return {'ok': true};
      case '/web/catalog':
        return {
          'rows': [
            for (final (i, v) in [
              ('Áo sơ mi trắng học sinh', 'M', 'Trắng', 12, 150000),
              ('Áo sơ mi trắng học sinh', 'L', 'Trắng', 3, 150000),
              ('Quần tây xanh than', '30', 'Xanh than', 0, 220000),
              ('Váy đồng phục', 'S', 'Xám', 8, 185000),
            ].indexed)
              {
                'id': 'v$i',
                'product_id': 'p${v.$1.hashCode}',
                'name': v.$1,
                'size': v.$2,
                'color': v.$3,
                'sku': 'SP-00${i + 1}',
                'price': v.$5,
                'quantity': v.$4,
                'low_stock_threshold': 5,
                'active': i == 3 ? 0 : 1,
              },
          ],
          'cursor': '',
          'has_more': false,
        };
      case '/staff':
        return {
          'users': [
            {
              'id': 'u1',
              'username': 'chu',
              'display_name': 'Ngọc Thanh',
              'role': 'owner',
              'active': 1,
            },
            {
              'id': 'u2',
              'username': 'thungan1',
              'display_name': 'Lan Anh',
              'role': 'cashier',
              'active': 1,
            },
            {
              'id': 'u3',
              'username': 'kho1',
              'display_name': 'Minh Tuấn',
              'role': 'warehouse',
              'active': 0,
            },
          ],
        };
      case '/management':
        return {
          'stores': stores,
          'devices': [
            {
              'id': 'w1',
              'store_id': 's1',
              'code': 'B1',
              'name': 'Quầy thu ngân',
              'status': 'approved',
              'claimed': 1,
            },
            {
              'id': 'w2',
              'store_id': 's1',
              'code': 'B2',
              'name': 'Máy kho',
              'status': 'pending',
              'claimed': 1,
            },
          ],
          'users': [
            {
              'id': 'u2',
              'display_name': 'Lan Anh',
              'username': 'thungan1',
              'active': 1,
            },
          ],
          'assignments': [
            {'store_id': 's1', 'user_id': 'u2', 'role': 'cashier', 'active': 1},
          ],
        };
      case '/reports/options':
        return {'stores': stores, 'schools': [], 'can_all_stores': false};
      case '/reports/daily':
        return {
          'rows': [
            for (var i = 0; i < 12; i++)
              day(now.subtract(Duration(days: 11 - i)), i),
          ],
          'next_cursor': null,
          'feed_cursor': '1',
          'stores': stores,
        };
      case '/reports/refresh':
        return {'rows': [], 'generated_at': now.toUtc().toIso8601String()};
      case '/reports/details':
        final kind = Uri.parse('http://x/$path').queryParameters['kind'];
        final rows = switch (kind) {
          'stock' => [
            for (final (n, sz, q, r) in [
              ('Áo sơ mi trắng học sinh', 'M', 24, 2),
              ('Áo sơ mi trắng học sinh', 'L', 3, 1),
              ('Quần tây xanh than', '30', 0, 0),
              ('Váy xếp ly đồng phục', 'S', 12, 0),
            ])
              {
                'store_id': 's1',
                'id': '$n$sz',
                'name': n,
                'size': sz,
                'color': 'Trắng',
                'quantity': '$q',
                'reserved': '$r',
                'unit_cost': '85000',
              },
          ],
          'debts' => [
            {
              'store_id': 's1',
              'id': 'd1',
              'code': 'HD-20261120-001',
              'customer_name': 'Trần Văn Minh',
              'amount': '1250000',
              'due_date': vn(now.subtract(const Duration(days: 9))),
            },
            {
              'store_id': 's1',
              'id': 'd2',
              'code': 'HD-20261203-004',
              'customer_name': 'Lê Thị Hoa',
              'amount': '480000',
              'due_date': vn(now.add(const Duration(days: 12))),
            },
          ],
          _ => [
            {
              'store_id': 's1',
              'id': 't1',
              'code': 'MR-0012',
              'customer_name': 'Phạm Quốc Anh',
              'due_date': vn(now.subtract(const Duration(days: 2))),
              'status': 1,
              'amount': '650000',
            },
          ],
        };
        return {
          'rows': rows,
          'next_cursor': null,
          'generated_at': now.toUtc().toIso8601String(),
        };
    }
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

  Future<void> webLogin(
    WidgetTester tester,
    String role,
    double w,
    double h,
  ) async {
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
    await shot(tester, 'web_enroll_${w.toInt()}');
    Finder field(String label) => find.widgetWithText(TextField, label);
    await tester.tap(find.text('Cài đặt kết nối'));
    await settle(tester);
    await shot(tester, 'web_settings_${w.toInt()}');
    await tester.enterText(field('Mã cửa hàng'), 's1');
    await tester.enterText(field('Mã trình duyệt'), 'w1');
    await tester.tap(find.text('Xong'));
    await settle(tester);
    await shot(tester, 'web_login_${w.toInt()}');
    await tester.enterText(field('Tài khoản'), 'lan.nguyen');
    await tester.enterText(field('Mật khẩu'), 'fixture-password-only');
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
    await settle(tester);
  }

  testWidgets('Web: chủ 1280', skip: !enabled, (tester) async {
    await webLogin(tester, 'owner', 1280, 800);
    await shot(tester, 'web_dashboard_1280');
    for (final (page, name) in [
      ('Kho hàng', 'stock'),
      ('Công nợ', 'debts'),
      ('May riêng', 'tailoring'),
      ('Báo cáo', 'reports'),
      ('Sản phẩm', 'catalog'),
      ('Nhân viên', 'staff'),
      ('Cửa hàng và máy', 'devices'),
    ]) {
      await tester.tap(find.text(page).first);
      await shot(tester, 'web_${name}_1280');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Web: kế toán 390', skip: !enabled, (tester) async {
    await webLogin(tester, 'accountant', 390, 844);
    await shot(tester, 'web_dashboard_390');
    await tester.tap(find.text('Menu'));
    await shot(tester, 'web_menu_390');
    await tester.tap(find.text('Kho hàng').last);
    await shot(tester, 'web_stock_390');
    await tester.pumpWidget(const SizedBox());
  });
}
