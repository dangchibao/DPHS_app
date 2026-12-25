import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/core/ui/app_theme.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_shift_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_stock_page.dart';

typedef Json = Map<String, Object?>;

class _Api extends CloudApi {
  _Api(this.handler) : super('https://fixture.test');
  final FutureOr<Json> Function(Uri uri, Json? body) handler;
  final gets = <Uri>[];
  final posts = <Json>[];
  @override
  Future<Json> send(
    String path, {
    Json? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    final uri = Uri.parse(path);
    body == null ? gets.add(uri) : posts.add(body);
    return handler(uri, body);
  }
}

Future<void> _mount(
  WidgetTester t,
  Widget page, {
  double width = 1280,
  double height = 900,
}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: page),
    ),
  );
  await t.pumpAndSettle();
}

Json _shift(Uri uri, {int page = 1}) {
  final all = uri.queryParameters['all'] == '1';
  Json group(String source, String method, int amount, [String? direction]) => {
    'source': source,
    'method': method,
    'direction': direction ?? 'receive',
    'count': 1,
    'amount': amount,
  };
  return {
    'day': uri.queryParameters['day'],
    'all': all,
    'can_view_all': true,
    'groups': [
      group('sale', 'cash', 500000),
      group('sale', 'bank', 300000),
      group('debt', 'cash', 120000),
      group('return', 'cash', 70000, 'refund'),
    ],
    'staff': [
      {'user_id': 'u1', 'display_name': 'Lan', 'cash': 550000, 'bank': 300000},
    ],
    'sales': {'count': 3, 'total': 900000},
    'rows': [
      {
        'id': 'p1',
        'created_at': '2026-12-25T02:15:00.000Z',
        'amount': 70000,
        'method': 'cash',
        'direction': 'refund',
        'code': 'DT-CN01-WEB-20261225-004',
        'source': 'return',
        'user_name': 'Lan',
        'customer_name': null,
      },
    ],
    'has_more': page == 1,
  };
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final width in [320.0, 1280.0]) {
    testWidgets('Tiền trong ca trừ tiền hoàn và đếm két ở ${width.toInt()} px', (
      t,
    ) async {
      final api = _Api((uri, _) => _shift(uri));
      addTearDown(api.close);
      WebShiftPage page() =>
          WebShiftPage(api: api, storeId: 's1', canViewAll: true);
      // Danh sách chỉ dựng phần đang thấy nên dùng khung cao để đọc hết trang.
      await _mount(t, page(), width: width, height: 2600);
      expect(api.gets.single.queryParameters, {'day': vnToday(), 'all': '1'});
      expect(find.text('550.000 đ'), findsWidgets);
      expect(find.text('-70.000 đ'), findsWidgets);
      expect(find.text('Phiếu đổi trả #004'), findsOneWidget);
      expect(find.text('09:15'), findsOneWidget);
      await t.enterText(_field('Tiền đầu ca'), '200000');
      await t.enterText(_field('Tiền đếm được'), '740000');
      await t.pumpAndSettle();
      expect(find.text('750.000 đ'), findsOneWidget);
      expect(find.text('Thiếu 10.000 đ so với sổ.'), findsOneWidget);
      await t.enterText(_field('Tiền đếm được'), '750000');
      await t.pumpAndSettle();
      expect(find.text('Khớp với sổ.'), findsOneWidget);
      // Mở lại trang: nhớ tiền đầu ca, không nhớ số đã đếm.
      await t.pumpWidget(const SizedBox());
      await _mount(t, page(), width: width, height: 2600);
      expect(
        t.widget<TextField>(_field('Tiền đầu ca')).controller!.text,
        '200.000',
      );
      expect(
        t.widget<TextField>(_field('Tiền đếm được')).controller!.text,
        isEmpty,
      );
      expect(api.posts, isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Đổi ngày bỏ số cũ ngay và không nhận phản hồi đến muộn', (
    t,
  ) async {
    final slow = Completer<Json>();
    var first = true;
    late Uri slowUri;
    final api = _Api((uri, _) {
      if (first) {
        first = false;
        return _shift(uri);
      }
      if (!slow.isCompleted && uri.queryParameters['all'] == '1') {
        slowUri = uri;
        return slow.future;
      }
      return {
        ..._shift(uri),
        'groups': <Json>[],
        'rows': <Json>[],
        'sales': {'count': 0, 'total': 0},
      };
    });
    addTearDown(api.close);
    await _mount(t, WebShiftPage(api: api, storeId: 's1', canViewAll: true));
    expect(
      t
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.chevron_right).first,
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await t.tap(find.byTooltip('Ngày trước'));
    await t.pump();
    expect(find.text('550.000 đ'), findsNothing);
    await t.tap(find.text('Tôi thu'));
    await t.pumpAndSettle();
    expect(find.text('Chưa có khoản thu hoặc hoàn tiền'), findsOneWidget);
    slow.complete(_shift(slowUri));
    await t.pumpAndSettle();
    expect(find.text('550.000 đ'), findsNothing);
    expect(find.text('Nhân viên'), findsNothing);
  });

  Json variant(String id, int stock, {int held = 0}) => {
    'id': id,
    'product_id': 'p1',
    'sku': 'SKU-$id',
    'name': 'Áo sơ mi',
    'size': id,
    'color': 'Trắng',
    'price': 100000,
    'store_quantity': stock,
    'device_quantity': stock,
    'reserved_quantity': held,
    'low_stock_threshold': 1,
  };

  testWidgets('Kiểm kê bằng quét và gõ số, tồn đổi giữa chừng thì xem lại', (
    t,
  ) async {
    final stock = {'M': 5, 'L': 9};
    var changed = false;
    final api = _Api((uri, body) {
      if (body != null) {
        if (!changed) {
          changed = true;
          stock['L'] = 8;
          throw const CloudError(409, 'STOCK_CHANGED', 'Tồn kho vừa thay đổi.');
        }
        return {'ok': true, 'id': body['id']};
      }
      final q = uri.queryParameters;
      if (q['history'] case final String id) {
        return {
          'variant': variant(id, stock[id]!, held: id == 'M' ? 2 : 0),
          'rows': <Json>[],
        };
      }
      final only = q['search'];
      return {
        'rows': [
          for (final id in stock.keys)
            if (only == null || only.isEmpty || only == 'SKU-$id')
              variant(id, stock[id]!, held: id == 'M' ? 2 : 0),
        ],
      };
    });
    addTearDown(api.close);
    await _mount(t, WebStockPage(api: api, canWrite: true), width: 390);
    await t.tap(find.text('Kiểm kê'));
    await t.pumpAndSettle();
    Future<void> scan(String code) async {
      final field = find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.hintText == 'Tìm sản phẩm cần đếm',
      );
      await t.ensureVisible(field);
      await t.enterText(field, code);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }

    for (var i = 0; i < 3; i++) {
      await scan('SKU-M');
    }
    expect(find.textContaining('Thiếu 2'), findsOneWidget);
    expect(find.text('Lưu 1 dòng lệch'), findsOneWidget);
    await scan('');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('size-L')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('size-L')));
    await t.pumpAndSettle();
    expect(find.textContaining('Chưa nhập số đếm'), findsOneWidget);
    await t.tap(find.text('Lưu 1 dòng lệch'));
    await t.pumpAndSettle();
    expect(find.text('Nhập số đếm được cho từng dòng.'), findsOneWidget);
    expect(api.posts, isEmpty);
    await t.enterText(_field('Đếm được').first, '9');
    await t.pumpAndSettle();
    expect(find.textContaining('Khớp với sổ'), findsOneWidget);
    await t.tap(find.text('Lưu 1 dòng lệch'));
    await t.pumpAndSettle();
    // Vừa bán một size L: số trên sổ mới là 8, số đã đếm được giữ nguyên.
    expect(find.text('Tồn kho vừa thay đổi.'), findsOneWidget);
    expect(find.textContaining('Trên sổ 8'), findsOneWidget);
    expect(find.textContaining('Thừa 1'), findsOneWidget);
    await t.tap(find.text('Lưu 2 dòng lệch'));
    await t.pumpAndSettle();
    expect(find.text('Đã lưu kiểm kê.'), findsOneWidget);
    expect(api.posts, hasLength(2));
    expect(api.posts.last['kind'], 'adjustment');
    expect(api.posts.last['id'], api.posts.first['id']);
    expect(api.posts.last['reason'], startsWith('Kiểm kê '));
    expect(api.posts.first['lines'], [
      {'variant_id': 'M', 'quantity': -2, 'expected': 5},
    ]);
    expect(api.posts.last['lines'], [
      {'variant_id': 'L', 'quantity': 1, 'expected': 8},
      {'variant_id': 'M', 'quantity': -2, 'expected': 5},
    ]);
    expect(t.takeException(), isNull);
  });

  testWidgets('Quét thêm khi đang lưu và tải lại lỗi giữ nguyên phiếu', (
    t,
  ) async {
    final sent = Completer<Json>();
    var broken = false;
    final api = _Api((uri, body) {
      if (body != null) return sent.future;
      final q = uri.queryParameters;
      if (q['history'] case final String id) {
        if (broken && id == 'L') throw TimeoutException('QA');
        return {'variant': variant(id, 1), 'rows': <Json>[]};
      }
      return {
        'rows': [variant('M', 5), variant('L', 9)],
      };
    });
    addTearDown(api.close);
    await _mount(t, WebStockPage(api: api, canWrite: true));
    await t.tap(find.text('Kiểm kê'));
    await t.pumpAndSettle();
    for (final id in ['M', 'L']) {
      await t.tap(find.byKey(ValueKey('size-$id')));
      await t.pumpAndSettle();
      await t.enterText(_field('Đếm được').first, '4');
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Lưu 2 dòng lệch'));
    await t.pump();
    // Máy quét gõ như bàn phím nên vẫn tới được ô tìm khi phiếu đang gửi.
    final picker = t.widget<ProductPicker>(find.byType(ProductPicker));
    picker.onScan!(variant('M', 5));
    picker.onPick(variant('XL', 2));
    await t.pump();
    expect(find.textContaining('XL/Trắng'), findsNothing);
    broken = true;
    sent.completeError(
      const CloudError(409, 'STOCK_CHANGED', 'Tồn kho vừa thay đổi.'),
    );
    await t.pumpAndSettle();
    // Một dòng tải lại lỗi thì không dòng nào đổi số.
    expect(find.text('Tồn kho vừa thay đổi.'), findsOneWidget);
    expect(find.textContaining('Trên sổ 5'), findsOneWidget);
    expect(find.textContaining('Trên sổ 9'), findsOneWidget);
    expect(find.text('Lưu 2 dòng lệch'), findsOneWidget);
    expect(api.posts.single['lines'], [
      {'variant_id': 'L', 'quantity': -5, 'expected': 9},
      {'variant_id': 'M', 'quantity': -1, 'expected': 5},
    ]);
    expect(t.takeException(), isNull);
  });

  testWidgets('Kiểm kê không cho đếm ít hơn số đang giữ cho khách', (t) async {
    final api = _Api(
      (_, _) => {
        'rows': [variant('M', 5, held: 2)],
      },
    );
    addTearDown(api.close);
    await _mount(t, WebStockPage(api: api, canWrite: true));
    await t.tap(find.text('Kiểm kê'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('size-M')));
    await t.pumpAndSettle();
    await t.enterText(_field('Đếm được'), '1');
    await t.pumpAndSettle();
    await t.tap(find.text('Lưu 1 dòng lệch'));
    await t.pumpAndSettle();
    expect(find.textContaining('Giải phóng phiếu giữ'), findsOneWidget);
    expect(api.posts, isEmpty);
  });

  for (final width in [320.0, 1280.0]) {
    testWidgets('Bấm mặt hàng mở thẻ kho ở ${width.toInt()} px', (t) async {
      final api = _Api((uri, _) {
        final q = uri.queryParameters;
        if (q['history'] == null) {
          return {
            'rows': [variant('M', 3)],
          };
        }
        if (q['page'] == '2') throw TimeoutException('QA');
        return {
          'variant': variant('M', 3, held: 1),
          'rows': [
            {
              'id': 'm2',
              'kind': 'sale',
              'quantity': -2,
              'balance': 3,
              'created_at': '2026-12-25T03:00:00.000Z',
              'reason': 'Bán',
              'own': 1,
              'document_code': 'HD-CN01-WEB-20261225-001',
              'user_name': 'Lan',
            },
            {
              'id': 'm1',
              'kind': 'receipt',
              'quantity': 5,
              'balance': 5,
              'created_at': '2026-12-24T03:00:00.000Z',
              'reason': 'Nhập đợt 1',
              'own': 0,
              'device_name': 'Máy kho',
              'user_name': 'Bình',
            },
          ],
          'has_more': true,
        };
      });
      addTearDown(api.close);
      await _mount(t, WebStockPage(api: api, canWrite: true), width: width);
      await t.ensureVisible(find.textContaining('Áo sơ mi · M/Trắng'));
      await t.tap(find.textContaining('Áo sơ mi · M/Trắng'));
      await t.pumpAndSettle();
      expect(find.text('3 (đang giữ 1)'), findsOneWidget);
      expect(find.text('Bán hàng'), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      expect(find.text('Hóa đơn #001 · Lan'), findsOneWidget);
      expect(find.text('Nhập đợt 1 · Bình · Máy kho'), findsOneWidget);
      await t.ensureVisible(find.byTooltip('Trang tiếp').last);
      await t.tap(find.byTooltip('Trang tiếp').last);
      await t.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
