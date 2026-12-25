import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/core/ui/app_theme.dart';
import 'package:ngoc_thanh_pos/features/web/web_pos_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_session.dart';
import 'package:ngoc_thanh_pos/features/web/web_shell.dart';
import 'package:ngoc_thanh_pos/features/web/web_status.dart';

import 'package:ngoc_thanh_pos/features/reports/report_service.dart';
import 'package:ngoc_thanh_pos/features/web/web_pages.dart';
import 'package:ngoc_thanh_pos/features/web/web_data.dart';

import 'screenshots_test.dart' as shots show loadFonts, shot, enabled, frame;

typedef RowData = Map<String, Object?>;

RowData item(String code) => {
  'id': code,
  'sku': code,
  'name': 'Áo $code',
  'size': 'M',
  'color': 'Trắng',
  'price': 100000,
  'device_quantity': 30,
  'reserved_quantity': 0,
};

class CounterApi extends CloudApi {
  CounterApi() : super('https://fixture.test');
  final searches = <String>[];
  List<RowData>? variants;
  bool allowReorder = false;
  final orders = <RowData>[];
  final price = Completer<RowData>();
  final slowScan = Completer<void>();
  Completer<void>? pendingPayment;
  Object? firstFailure;
  bool hasReservation = false;
  bool slow = false, retry = false, promo = false, changed = false;
  int quotes = 0;
  bool rulesDown = false;
  @override
  Future<RowData> send(
    String path, {
    RowData? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    final uri = Uri.parse(path);
    if (rulesDown &&
        const {'/web/rules', '/web/schools', '/web/combos'}.contains(path)) {
      throw path == '/web/schools'
          ? const CloudError(403, 'FORBIDDEN', 'Không có quyền')
          : TimeoutException('QA');
    }
    if (uri.path == '/web/reservations' && hasReservation) {
      final doc = {
        'state': 'active',
        'code': 'DH-QA',
        'id': 'hold',
        'customer_id': 'c',
        'customer_name': 'Khách giữ',
        'total': 100000,
      };
      if (uri.queryParameters['id'] == 'hold') {
        return {
          'document': {...doc, 'own': true},
          'lines': [
            {
              ...item('B'),
              'variant_id': 'B',
              'quantity': 1,
              'unit_price': 100000,
            },
          ],
        };
      }
      return {
        'rows': [
          {...doc, 'own': 1},
        ],
      };
    }
    if (uri.path == '/web/sell/products') {
      final code = uri.queryParameters['search'] ?? '';
      if (code.isNotEmpty) {
        searches.add(code);
        if (slow) await slowScan.future;
      }
      return {
        'rows': variants ?? [item(code.isEmpty ? 'A' : code)],
      };
    }
    if (uri.path == '/web/customers') {
      return {
        'rows': [
          {'id': 'customer', 'name': 'Khách QA', 'phone': '0888'},
        ],
      };
    }
    if (uri.path == '/web/invoices' &&
        uri.queryParameters['customer_id'] == 'customer') {
      if (uri.queryParameters['reorder_id'] == 'invoice') {
        return {
          'rows': [
            {
              ...item('A'),
              'quantity': 1,
              'device_quantity': allowReorder ? 1 : 0,
            },
          ],
        };
      }
      return {
        'rows': [
          {
            'id': 'invoice',
            'code': 'HD-QA',
            'type': 'HD',
            'total': 90000,
            'issued_at': '2026-12-01T00:00:00Z',
          },
        ],
      };
    }
    if (uri.path == '/web/rules' && promo) {
      return {
        'rows': [
          {'kind': 'promotion', 'name': 'Ưu đãi hè', 'id': 'promo'},
        ],
      };
    }
    if (uri.path == '/web/sell/checkout') {
      if (body!['quote'] == true) {
        quotes++;
        return price.future;
      }
      orders.add(body);
      if (pendingPayment != null) await pendingPayment!.future;
      if (firstFailure != null && orders.length == 1) throw firstFailure!;
      if (changed && orders.length == 1) {
        throw const CloudError(409, 'PRICE_CHANGED', 'Giá đã thay đổi.');
      }
      if (retry && orders.length == 1) throw TimeoutException('QA');
      final total = body['expected_total'] as int;
      final given = body['received'] as int;
      final paid = given.clamp(0, total);
      return {
        'document_id': body['id'],
        'code': 'HD-QA',
        'total': total,
        'paid': paid,
        'debt': total - paid,
        'change': given - paid,
      };
    }
    return {'rows': []};
  }
}

Future<void> mount(
  WidgetTester t,
  Widget child, {
  double width = 1280,
  double height = 900,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, height);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    RepaintBoundary(
      key: shots.frame,
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> scan(WidgetTester t, String code) async {
  final field = find.descendant(
    of: find.byType(ProductPicker),
    matching: find.byType(TextField),
  );
  await t.enterText(field, code);
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pump();
}

void main() {
  for (final spec in const {
    'owner': ['Tổng quan', 'Báo cáo', 'Kho hàng'],
    'manager': ['Tổng quan', 'Bán hàng', 'Kho hàng'],
    'cashier': ['Bán hàng', 'Hóa đơn', 'Giữ hàng'],
    'warehouse': ['Kho hàng', 'Chuyển kho', 'Giữ hàng'],
    'accountant': ['Công nợ', 'Báo cáo', 'Lương'],
  }.entries) {
    testWidgets('Lối tắt theo vai trò ${spec.key} ở 320 px', (t) async {
      final api = CounterApi()..token = 'qa';
      final session = WebSession(api)
        ..accept({
          'user': {'id': 'u', 'name': 'Thử', 'role': spec.key},
          'store_id': 's',
          'device_id': 'd',
          'expires_at': DateTime.now()
              .add(const Duration(hours: 1))
              .toIso8601String(),
        });
      addTearDown(session.dispose);
      await mount(t, WebWorkspace(session: session), width: 320, height: 700);
      expect(
        t
            .widgetList<NavigationDestination>(
              find.byType(NavigationDestination),
            )
            .map((d) => d.label),
        [...spec.value, 'Menu'],
      );
      expect(
        t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      if (spec.key == 'cashier') {
        await t.tap(find.byType(NavigationDestination).first);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('size-A')));
        await t.pumpAndSettle();
        t.view.physicalSize = const Size(1280, 800);
        await t.pumpAndSettle();
        expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
        t.view.physicalSize = const Size(390, 700);
        await t.pumpAndSettle();
        expect(find.textContaining('Xem giỏ · 1 món'), findsOneWidget);
        await t.tap(find.byType(NavigationDestination).at(2));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), 'DH-QA');
        await t.tap(find.text('Đang giữ'));
        await t.pumpAndSettle();
        t.view.physicalSize = const Size(1280, 800);
        await t.pumpAndSettle();
        expect(find.text('DH-QA'), findsOneWidget);
        expect(t.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
      }
    });
  }
  testWidgets(
    'Cảnh báo mở danh sách chỉ xem đúng cửa hàng và điều kiện quá hẹn',
    (t) async {
      final hub =
          WebDataHub(CounterApi(), clock: () => DateTime.utc(2026, 12, 12, 18))
            ..store = 'all'
            ..loadedAt = DateTime.utc(2026, 12, 12, 18);
      addTearDown(hub.dispose);
      hub.data = ReportData(
        hub.range,
        {
          for (final k in [
            'revenue',
            'gross_profit',
            'invoices',
            'debt',
            'overdue',
          ])
            k: BigInt.zero,
        },
        {
          for (final name in [
            'Doanh thu theo ngày',
            'Sản phẩm · lãi gộp',
            'Công nợ hiện tại',
            'Tồn kho hiện tại',
          ])
            name: const ReportTable([], []),
          'Đơn may riêng': ReportTable(
            ['Cửa hàng', 'Mã', 'Khách', 'Hẹn trả', 'Trạng thái', 'Giá trị'],
            [
              ['CN01', 'MR-A', 'An', '2026-12-12', 'Đang may', BigInt.one],
              ['CN02', 'MR-B', 'Bình', '2026-12-12', 'Đã giao', BigInt.one],
              ['CN02', 'MR-C', 'Cúc', '2026-12-13', 'Mới nhận', BigInt.one],
            ],
          ),
        },
        '2026-12-12',
        storeLabel: 'Toàn hệ thống',
      );
      await mount(
        t,
        DashboardPage(
          hub: hub,
          userName: 'QA',
          hasReports: true,
          shortcuts: const [],
        ),
      );
      await t.tap(find.text('1 đơn may riêng quá hẹn trả'));
      await t.pumpAndSettle();
      expect(find.text('MR-A'), findsOneWidget);
      expect(find.text('CN01'), findsOneWidget);
      expect(find.text('MR-B'), findsNothing);
      expect(find.text('MR-C'), findsNothing);
      await t.tap(find.text('Tất cả'));
      await t.pumpAndSettle();
      expect(find.text('MR-B'), findsOneWidget);
      expect(find.text('MR-C'), findsOneWidget);
    },
  );
  testWidgets(
    'Gom đúng mã và màu, khóa size đã hết hoặc đang giữ, tiền nhanh về đúng số nguyên',
    (t) async {
      final api = CounterApi()
        ..variants = [
          {
            ...item('A'),
            'product_id': 'p',
            'device_quantity': 2,
            'reserved_quantity': 1,
          },
          {
            ...item('A'),
            'product_id': 'p',
            'id': 'B',
            'size': 'L',
            'device_quantity': 1,
            'reserved_quantity': 1,
            'price': 120000,
          },
          {...item('A'), 'product_id': 'p', 'id': 'C', 'color': 'Đỏ'},
          {...item('A'), 'product_id': 'other', 'id': 'D'},
        ];
      await mount(t, WebPosPage(api: api));
      expect(find.text('Áo A · Trắng'), findsNWidgets(2));
      expect(find.text('Áo A · Đỏ'), findsOneWidget);
      Finder size(String id) => find.byKey(ValueKey('size-$id'));
      expect(t.widget<OutlinedButton>(size('B')).onPressed, isNull);
      await t.tap(size('A'));
      await t.pumpAndSettle();
      expect(t.widget<OutlinedButton>(size('A')).onPressed, isNull);
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.add_circle_outline),
            )
            .onPressed,
        isNull,
      );
      await t.tap(find.text('200.000'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<TextField>(find.widgetWithText(TextField, 'Khách đưa'))
            .controller!
            .text,
        '200.000',
      );
      await t.tap(find.textContaining('Thanh toán 100.000'));
      await t.pumpAndSettle();
      expect(api.orders.single['received'], 200000);
      expect(api.orders.single['items'], [
        {'variant_id': 'A', 'quantity': 1},
      ]);
    },
  );

  testWidgets('Cất giỏ, đổi khách và tính lại giá trước khi thu tiền', (
    t,
  ) async {
    final api = CounterApi();
    await mount(t, WebPosPage(api: api));
    await scan(t, 'A');
    await t.pumpAndSettle();
    await t.tap(find.text('200.000'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cất giỏ'));
    await t.pumpAndSettle();
    expect(find.text('Giỏ hàng (0)'), findsOneWidget);
    await scan(t, 'B');
    await t.pumpAndSettle();
    await t.tap(find.text('Giỏ tạm (1)'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Giỏ 1 · Khách lẻ'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(api.quotes, 1);
    expect(api.orders, isEmpty);
    api.price.complete({
      'quote': {'subtotal': 100000, 'total': 100000},
    });
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(api.orders.single['items'], [
      {'variant_id': 'A', 'quantity': 1},
    ]);
    expect(api.orders.single['received'], 200000);
    await t.tap(find.text('Bán đơn mới'));
    await t.pumpAndSettle();
    expect(find.text('Giỏ tạm (1)'), findsOneWidget);
  });

  testWidgets(
    'Mua lại kiểm tồn, báo giá mới và hoàn tác trước khi thanh toán',
    (t) async {
      final api = CounterApi();
      await mount(t, WebPosPage(api: api));
      await t.tap(find.text('Thêm khách hàng'));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'Tên khách hàng (tùy chọn)'),
        'Khách QA',
      );
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await t.tap(find.text('Chọn'));
      await t.pumpAndSettle();
      await t.tap(find.text('Lịch sử mua'));
      await t.pumpAndSettle();
      expect(find.text('HD-QA'), findsOneWidget);
      await t.tap(find.text('Mua lại'));
      await t.pumpAndSettle();
      expect(find.textContaining('không đủ hàng'), findsOneWidget);
      api.allowReorder = true;
      api.price.complete({
        'quote': {'subtotal': 100000, 'total': 100000},
      });
      await t.tap(find.text('Mua lại'));
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
      await t.tap(find.byTooltip('Hoàn tác thay đổi hàng'));
      await t.pumpAndSettle();
      expect(find.text('Giỏ hàng (0)'), findsOneWidget);
      expect(api.orders, isEmpty);
    },
  );

  testWidgets('Mở gợi ý size tại quầy trên màn hình nhỏ không làm mất giỏ', (
    t,
  ) async {
    await mount(t, WebPosPage(api: CounterApi()), width: 320, height: 700);
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    await t.tap(find.text('Gợi ý size'));
    await t.pumpAndSettle();
    expect(find.text('Chưa có bảng size'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(find.textContaining('Xem giỏ · 1 món'), findsOneWidget);
  });

  setUpAll(() async {
    if (shots.enabled) await shots.loadFonts();
  });
  testWidgets('Mất phản hồi chỉ thử lại cùng mã và cùng nội dung', (t) async {
    final api = CounterApi()..retry = true;
    await mount(t, WebPosPage(api: api));
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(find.textContaining('Chưa xác nhận được'), findsOneWidget);
    await t.tap(find.text('Thử lại cùng đơn'));
    await t.pumpAndSettle();
    expect(api.orders, hasLength(2));
    expect(api.orders.first['expected_total'], 100000);
    expect(api.orders.first, equals(api.orders.last));
    expect(find.text('HD-QA'), findsOneWidget);
  });
  for (final (status, code) in [
    (429, 'BUSY'),
    (503, 'CLOUD_LIMIT'),
    (503, 'BUSY'),
  ]) {
    testWidgets(
      'Lỗi $status $code không tự bán tiếp, giữ nguyên mã khi gửi lại',
      (t) async {
        final api = CounterApi()
          ..firstFailure = CloudError(status, code, 'Thử lại');
        await mount(t, WebPosPage(api: api));
        await scan(t, 'A');
        await t.pumpAndSettle();
        await t.tap(find.textContaining('Thanh toán 100.000'));
        await t.pumpAndSettle();
        expect(find.text('Đã bán xong'), findsNothing);
        expect(api.orders, hasLength(1));
        expect(
          find.textContaining('Cloud đạt giới hạn'),
          status == 429 || code == 'CLOUD_LIMIT'
              ? findsOneWidget
              : findsNothing,
        );
        await t.tap(find.text('Thử lại cùng đơn'));
        await t.pumpAndSettle();
        expect(api.orders, hasLength(2));
        expect(api.orders.first, equals(api.orders.last));
        expect(find.text('HD-QA'), findsOneWidget);
      },
    );
  }
  for (final action in ['Hoàn tác thay đổi hàng', 'Bỏ khỏi giỏ', 'Bớt 1']) {
    testWidgets('$action làm trống giỏ thì xóa tiền khách đưa', (t) async {
      final api = CounterApi();
      await mount(t, WebPosPage(api: api));
      final field = find.widgetWithText(TextField, 'Khách đưa');
      await scan(t, 'A');
      await t.pumpAndSettle();
      await t.enterText(field, '200000');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller!.text, '200.000');
      await t.tap(find.byTooltip(action));
      await t.pumpAndSettle();
      expect(find.text('Giỏ hàng (0)'), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
      expect(t.widget<TextField>(field).enabled, isFalse);
      await scan(t, 'B');
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller!.text, '100.000');
      expect(t.widget<TextField>(field).enabled, isTrue);
      expect(api.orders, isEmpty);
    });
  }

  testWidgets('Gõ thẳng số lượng trong giỏ, không vượt số còn tại quầy', (
    t,
  ) async {
    final api = CounterApi();
    await mount(t, WebPosPage(api: api), width: 320, height: 700);
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Xem giỏ'));
    await t.pumpAndSettle();
    Future<void> type(String value) async {
      await t.tap(find.byTooltip('Bấm để nhập số lượng'));
      await t.pumpAndSettle();
      final input = find.widgetWithText(TextField, 'Nhập số lượng');
      expect(t.widget<TextField>(input).controller!.selection.start, 0);
      await t.enterText(input, value);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }

    await type('25');
    expect(find.text('Giỏ hàng (25)'), findsOneWidget);
    expect(find.textContaining('Thanh toán 2.500.000'), findsOneWidget);
    await type('31');
    expect(find.text('Nhập số từ 0 đến 30.'), findsOneWidget);
    await t.tap(find.text('Quay lại').last);
    await t.pumpAndSettle();
    expect(find.text('Giỏ hàng (25)'), findsOneWidget);
    await type('0');
    expect(find.text('Giỏ hàng (0)'), findsOneWidget);
    await t.tap(find.byTooltip('Hoàn tác thay đổi hàng'));
    await t.pumpAndSettle();
    expect(find.text('Giỏ hàng (25)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Có số điện thoại nhưng thiếu tên khách thì nhắc trước khi thu', (
    t,
  ) async {
    final api = CounterApi();
    await mount(t, WebPosPage(api: api));
    await scan(t, 'A');
    await t.pumpAndSettle();
    await t.tap(find.text('Thêm khách hàng'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Số điện thoại'), '0901');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(find.textContaining('chưa có tên khách'), findsOneWidget);
    expect(api.orders, isEmpty);
    await t.enterText(
      find.widgetWithText(TextField, 'Tên khách hàng (tùy chọn)'),
      'An',
    );
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(api.orders.single['customer_name'], 'An');
    expect(api.orders.single['phone'], '0901');
  });

  testWidgets('Chưa tải được ưu đãi thì báo rõ và cho tải lại', (t) async {
    final api = CounterApi()..rulesDown = true;
    await mount(t, WebPosPage(api: api));
    // Trường học bị từ chối quyền nên không nhắc thử lại.
    expect(
      find.text('Chưa tải được ưu đãi, combo. Vẫn bán được theo giá niêm yết.'),
      findsOneWidget,
    );
    api
      ..rulesDown = false
      ..promo = true;
    await t.tap(find.text('Tải lại'));
    await t.pumpAndSettle();
    expect(find.textContaining('Chưa tải được'), findsNothing);
    await t.tap(find.text('Ưu đãi'));
    await t.pumpAndSettle();
    expect(find.text('Khuyến mãi'), findsOneWidget);
  });

  testWidgets('Bấm hai lần chỉ thu một lần, giỏ mới không mang tiền thừa', (
    t,
  ) async {
    final api = CounterApi()..pendingPayment = Completer<void>();
    await mount(t, WebPosPage(api: api));
    await scan(t, 'A');
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Khách đưa'), '150000');
    await t.pumpAndSettle();
    expect(find.text('Trả lại khách'), findsOneWidget);
    final pay = find.textContaining('Thanh toán 100.000');
    await t.tap(pay);
    await t.tap(pay);
    await t.pump();
    expect(api.orders, hasLength(1));
    expect(api.orders.single['received'], 150000);
    api.pendingPayment!.complete();
    await t.pumpAndSettle();
    await t.tap(find.text('Bán đơn mới'));
    await t.pumpAndSettle();
    await scan(t, 'B');
    await t.pumpAndSettle();
    expect(find.text('Trả lại khách'), findsOneWidget);
    expect(find.text('50.000 đ'), findsNothing);
    await t.tap(pay);
    await t.pumpAndSettle();
    expect(api.orders, hasLength(2));
    expect(api.orders.last['received'], 100000);
    expect(api.orders.last['id'], isNot(api.orders.first['id']));
  });
  testWidgets('Giá quầy thay đổi cần xem tổng mới trước khi gửi lại', (
    t,
  ) async {
    final api = CounterApi()..changed = true;
    await mount(t, WebPosPage(api: api));
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(find.text('Đang tính giá…'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 500));
    api.price.complete({
      'quote': {'total': 120000, 'subtotal': 120000, 'promotion_discount': 0},
    });
    await t.pumpAndSettle();
    expect(find.textContaining('Thanh toán 120.000'), findsOneWidget);
    expect(api.orders, hasLength(1));
    expect(api.quotes, 1);
  });
  testWidgets('Không ghi nợ khi thu ngân quay lại bước xác nhận', (t) async {
    final api = CounterApi();
    await mount(t, WebPosPage(api: api));
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    await t.tap(find.text('Thêm khách hàng'));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'Tên khách hàng (tùy chọn)'),
      'An',
    );
    await t.enterText(find.widgetWithText(TextField, 'Khách đưa'), '60000');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Thanh toán và ghi nợ'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('An · Đã nhận 60.000 đ. Còn nợ 40.000 đ.'),
      findsOneWidget,
    );
    await t.tap(find.text('Quay lại'));
    await t.pumpAndSettle();
    expect(api.orders, isEmpty);
    expect(find.textContaining('Thanh toán và ghi nợ'), findsOneWidget);
  });
  testWidgets('Enter HID và Enter bàn phím số giữ focus và không lặp mã', (
    t,
  ) async {
    final api = CounterApi()..slow = true;
    await mount(t, WebPosPage(api: api));
    final field = find.descendant(
      of: find.byType(ProductPicker),
      matching: find.byType(TextField),
    );
    await t.tap(field);
    await t.pump();
    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
    ]) {
      t.testTextInput.enterText(key == LogicalKeyboardKey.enter ? 'A' : 'B');
      await t.sendKeyEvent(key);
      await t.pump();
      expect(t.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(t.widget<TextField>(field).controller!.text, isEmpty);
    }
    api.slowScan.complete();
    await t.pumpAndSettle();
    expect(api.searches, ['A', 'A', 'B']);
    expect(find.textContaining('Thanh toán 300.000'), findsOneWidget);
    expect(api.orders, isEmpty);
  });
  testWidgets('Quầy 390 px chữ 130% khi bật bàn phím và nhập số tiền dài', (
    t,
  ) async {
    final api = CounterApi();
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.view.resetViewInsets);
    await mount(t, WebPosPage(api: api), width: 390, height: 844);
    await scan(t, 'đồng phục Trường THPT Nguyễn Thị Minh Khai');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Xem giỏ'));
    await t.pumpAndSettle();
    final field = find.widgetWithText(TextField, 'Khách đưa');
    await t.ensureVisible(field);
    await t.enterText(field, '123456789');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    await t.ensureVisible(field);
    await t.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    expect(
      find.textContaining('Thanh toán 100.000').hitTestable(),
      findsOneWidget,
    );
    expect(find.textContaining('123.356.789'), findsOneWidget);
    expect(api.orders, isEmpty);
    expect(t.takeException(), isNull);
  });
  for (final width in [320, 390, 768, 1024, 1280, 1440]) {
    testWidgets('Bố cục quầy $width px và giỏ dài', (t) async {
      final api = CounterApi();
      await mount(
        t,
        WebPosPage(api: api),
        width: width.toDouble(),
        height: 760,
      );
      await t.tap(find.byKey(const ValueKey('size-A')));
      await t.pumpAndSettle();
      if (shots.enabled && width == 390) {
        await shots.shot(t, 'ux13_products_390');
      }
      if (width < 830) {
        await t.tap(find.textContaining('Xem giỏ'));
        await t.pumpAndSettle();
      }
      expect(
        find.textContaining('Thanh toán 100.000').hitTestable(),
        findsOneWidget,
      );
      if (shots.enabled && (width == 390 || width == 1024)) {
        await shots.shot(t, 'ux13_cart_$width');
      }
      if (width < 830) {
        await t.tap(find.text('Thêm sản phẩm'));
        await t.pumpAndSettle();
      }
      for (var i = 1; i < 20; i++) {
        await scan(t, 'SP-$i');
      }
      await t.pumpAndSettle();
      if (width < 830) {
        await t.tap(find.textContaining('Xem giỏ'));
        await t.pumpAndSettle();
      }
      expect(
        find.textContaining('Thanh toán 2.000.000').hitTestable(),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      expect(api.orders, isEmpty);
    });
  }
  testWidgets('Enter không bị lượt tìm sau 350 ms ghi đè khi mạng chậm', (
    t,
  ) async {
    final api = CounterApi()..slow = true;
    final picked = <String>[];
    await mount(
      t,
      ProductPicker(
        client: OpsClient(api),
        onPick: (r) => picked.add(r['id'] as String),
      ),
    );
    await scan(t, 'A');
    await t.pump(const Duration(milliseconds: 400));
    api.slowScan.complete();
    await t.pumpAndSettle();
    expect(picked, ['A']);
    expect(api.searches, ['A']);
  });
  testWidgets('Quét A A B liên tục giữ cả ba lượt theo thứ tự', (t) async {
    final api = CounterApi()..slow = true;
    final picked = <String>[];
    await mount(
      t,
      ProductPicker(
        client: OpsClient(api),
        onPick: (r) => picked.add(r['id'] as String),
      ),
    );
    for (final code in ['A', 'A', 'B']) {
      await scan(t, code);
    }
    api.slowScan.complete();
    await t.pumpAndSettle();
    expect(picked, ['A', 'A', 'B']);
  });
  testWidgets('Bỏ ưu đãi trong lúc chờ giá không được hồi lại giá cũ', (
    t,
  ) async {
    final api = CounterApi()..promo = true;
    await mount(t, WebPosPage(api: api));
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    {
      await t.tap(find.text('Ưu đãi'));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Không áp dụng').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Ưu đãi hè').last);
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Ưu đãi hè').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Không áp dụng').last);
    await t.pumpAndSettle();
    expect(api.quotes, 1);
    api.price.complete({
      'quote': {
        'total': 50000,
        'subtotal': 100000,
        'promotion_discount': 50000,
      },
    });
    await t.pumpAndSettle();
    expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
    expect(find.textContaining('Thanh toán 50.000'), findsNothing);
  });
  testWidgets('Cảnh báo khi rời giỏ chưa rõ kết quả và trở về đúng đơn', (
    t,
  ) async {
    final api = CounterApi()
      ..token = 'qa'
      ..retry = true
      ..hasReservation = true;
    final session = WebSession(api)
      ..accept({
        'user': {'id': 'u', 'name': 'Thử', 'role': 'cashier'},
        'store_id': 's',
        'device_id': 'd',
        'expires_at': DateTime.now()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
    addTearDown(session.dispose);
    var guards = 0;
    await mount(
      t,
      WebStatusFrame(
        warnBeforeLeave: () {
          guards++;
          return () {
            guards--;
          };
        },
        child: WebWorkspace(session: session),
      ),
    );
    Future<void> tap(Finder target) async {
      await t.tap(target);
      await t.pumpAndSettle();
    }

    expect(guards, 0);
    await tap(find.byKey(const ValueKey('size-A')));
    expect(guards, 1);
    await tap(find.text('Cất giỏ'));
    expect(guards, 1);
    await tap(find.text('Giỏ tạm (1)'));
    await tap(find.textContaining('Giỏ 1 · Khách lẻ'));
    api.price.complete({
      'quote': {'subtotal': 100000, 'total': 100000},
    });
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    await tap(find.textContaining('Thanh toán 100.000'));
    expect(session.checkoutUnconfirmed, isTrue);
    await tap(find.widgetWithText(ListTile, 'Hóa đơn').first);
    expect(find.text('Về giỏ'), findsOneWidget);
    await tap(find.text('Về giỏ'));
    expect(find.text('Thử lại cùng đơn'), findsOneWidget);
    await tap(find.widgetWithText(ListTile, 'Giữ hàng').first);
    expect(find.textContaining('trước khi giao phiếu khác'), findsOneWidget);
    await tap(find.text('Giao hàng'));
    expect(find.text('Giao phiếu DH-QA'), findsNothing);
    expect(api.orders, hasLength(1));
    await tap(find.byTooltip('Tài khoản'));
    await tap(find.text('Đăng xuất').last);
    expect(find.textContaining('không thể thử lại cùng đơn'), findsOneWidget);
    await tap(find.text('Ở lại'));
    await tap(find.text('Thử lại cùng đơn'));
    expect(api.orders, hasLength(2));
    expect(api.orders.first, equals(api.orders.last));
    expect(session.checkoutUnconfirmed, isFalse);
    await tap(find.text('Bán đơn mới'));
    expect(guards, 0);
  });

  testWidgets('Đổi trang trong cùng phiên giữ nguyên giỏ bán lẻ', (t) async {
    final api = CounterApi()
      ..token = 'qa'
      ..hasReservation = true;
    final session = WebSession(api)
      ..accept({
        'user': {'id': 'u', 'name': 'Thử', 'role': 'cashier'},
        'store_id': 's',
        'device_id': 'd',
        'expires_at': DateTime.now()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
    addTearDown(session.dispose);
    await mount(t, WebWorkspace(session: session));
    Future<void> open(String page) async {
      await t.tap(find.widgetWithText(ListTile, page).first);
      await t.pumpAndSettle();
    }

    await open('Bán hàng');
    await t.tap(find.byKey(const ValueKey('size-A')));
    await t.pumpAndSettle();
    await open('Hóa đơn');
    await open('Bán hàng');
    expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
    await open('Giữ hàng');
    ScaffoldMessenger.of(t.element(find.text('Giao hàng')))
        .showSnackBar(const SnackBar(content: Text('Đã giữ hàng cho khách.')));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Giao hàng'));
    await t.pumpAndSettle();
    // Thông báo còn lại sẽ nằm đè nút Thanh toán của phiếu giao.
    expect(find.text('Đã giữ hàng cho khách.'), findsNothing);
    expect(find.text('Giao phiếu DH-QA'), findsOneWidget);
    expect(find.textContaining('Áo A'), findsNothing);
    expect(find.textContaining('Áo B'), findsOneWidget);
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(api.orders.single['reservation_id'], 'hold');
    expect(api.orders.single['items'], [
      {'variant_id': 'B', 'quantity': 1},
    ]);
    await t.tap(find.text('Bán đơn mới'));
    await t.pumpAndSettle();
    expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
    expect(find.textContaining('Áo B'), findsNothing);
    await t.tap(find.textContaining('Thanh toán 100.000'));
    await t.pumpAndSettle();
    expect(api.orders.last.containsKey('reservation_id'), isFalse);
    expect(api.orders.last.containsKey('customer_id'), isFalse);
    expect(api.orders.last['items'], [
      {'variant_id': 'A', 'quantity': 1},
    ]);
  });
}
