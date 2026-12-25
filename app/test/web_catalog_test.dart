import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_catalog_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';

void main() {
  for (final back in [false, true]) {
    testWidgets(
      'Đang lưu danh mục không đóng bằng ${back ? 'quay lại' : 'chạm ngoài'}',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final reply = Completer<http.Response>();
        Map<String, dynamic>? sent;
        var gets = 0, posts = 0;
        final api = CloudApi(
          'https://fixture.test',
          client: MockClient((request) async {
            if (request.method == 'GET') {
              gets++;
              return http.Response(
                '{"rows":[],"cursor":"","has_more":false}',
                200,
              );
            }
            posts++;
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            return reply.future;
          }),
        );
        addTearDown(api.close);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WebCatalogPage(
                api: api,
                storeId: 's1',
                deviceId: 'qa-web',
                userId: 'qa-owner',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thêm sản phẩm'));
        await tester.pumpAndSettle();
        for (final pair in [
          ('Tên sản phẩm', 'Áo QA'),
          ('Size', 'M'),
          ('Màu', 'Trắng'),
          ('SKU', 'QA-BUSY'),
          ('Giá bán (VND)', '1250000'),
          ('Giá vốn (VND)', '850.000 đ'),
          ('Lý do thay đổi', 'Kiểm lưu chậm'),
        ]) {
          final field = find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == pair.$1,
          );
          await tester.ensureVisible(field);
          await tester.enterText(field, pair.$2);
        }
        try {
          await tester.tap(find.text('Lưu sản phẩm'));
          await tester.pump();
          expect(posts, 1);
          final variant = (sent!['records'] as List)[1]['row'] as Map;
          expect(variant['price'], 1250000);
          expect(variant['cost'], 850000);
          expect((sent!['records'] as List)[2]['row']['threshold'], 5);
          expect(find.text('Đang xác nhận…'), findsOneWidget);
          if (back) {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tapAt(const Offset(5, 5));
          }
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('Đang xác nhận…'), findsOneWidget);
          expect(posts, 1);
          reply.complete(
            http.Response(
              jsonEncode({
                'acknowledged': [sent!['id']],
              }),
              200,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Lưu sản phẩm'), findsNothing);
          expect(gets, 2);
          await tester.tap(find.text('Thêm sản phẩm'));
          await tester.pumpAndSettle();
          await tester.tapAt(const Offset(5, 5));
          await tester.pumpAndSettle();
          expect(find.text('Lưu sản phẩm'), findsNothing);
          expect(tester.takeException(), isNull);
        } finally {
          if (!reply.isCompleted) {
            reply.complete(http.Response('{"error":"QA cleanup"}', 503));
            await tester.pumpAndSettle();
          }
        }
      },
    );
  }
  testWidgets('Trang tiếp trở về đầu danh sách sau khi đã cuộn cuối trang', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var page = 0;
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient((_) async {
        final start = page++ == 0 ? 1 : 51;
        return http.Response(
          jsonEncode({
            'rows': [
              for (var i = start; i < start + 50; i++)
                {
                  'name': 'Sản phẩm $i',
                  'size': 'M',
                  'color': 'Trắng',
                  'sku': 'SKU-$i',
                  'price': 150000,
                  'quantity': 0,
                  'low_stock_threshold': 5,
                  'active': 1,
                },
            ],
            'cursor': '$start',
            'has_more': start == 1,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebCatalogPage(
            api: api,
            storeId: 's1',
            deviceId: 'web',
            userId: 'u1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -10000));
    await tester.pumpAndSettle();
    expect(find.text('Sản phẩm 50 · M · Trắng'), findsOneWidget);
    await tester.tap(find.text('Trang tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('Sản phẩm 51 · M · Trắng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final editWhileLoading in [false, true]) {
    testWidgets(
      'Đổi tìm kiếm ${editWhileLoading ? 'khi đang tải' : 'sau khi tải'} rồi Trang tiếp bắt đầu từ đầu',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final requests = <Uri>[];
        final initial = Completer<http.Response>();
        http.Response page(String cursor, bool more) => http.Response(
          jsonEncode({'rows': [], 'cursor': cursor, 'has_more': more}),
          200,
        );
        final api = CloudApi(
          'https://fixture.test',
          client: MockClient((req) async {
            requests.add(req.url);
            if (requests.length == 1) return initial.future;
            return page('end', false);
          }),
        );
        addTearDown(api.close);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WebCatalogPage(
                api: api,
                storeId: 's1',
                deviceId: 'web',
                userId: 'u1',
              ),
            ),
          ),
        );
        await tester.pump();
        if (editWhileLoading) {
          await tester.enterText(find.byType(TextField), 'SKU-DAU');
        }
        initial.complete(page('old-cursor-200', true));
        await tester.pumpAndSettle();
        if (!editWhileLoading) {
          await tester.enterText(find.byType(TextField), 'SKU-DAU');
        }
        await tester.tap(find.text('Trang tiếp'));
        await tester.pumpAndSettle();
        expect(requests.length, 2);
        expect(requests.last.queryParameters['search'], 'SKU-DAU');
        expect(requests.last.queryParameters.containsKey('cursor'), isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('Trang tiếp giữ cursor khi không đổi bộ lọc, kể cả trang rỗng', (
    tester,
  ) async {
    final requests = <Uri>[];
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient((req) async {
        requests.add(req.url);
        return http.Response(
          jsonEncode({
            'rows': [],
            'cursor': requests.length == 1 ? 'scan-200' : 'scan-end',
            'has_more': requests.length == 1,
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebCatalogPage(
            api: api,
            storeId: 's1',
            deviceId: 'web',
            userId: 'u1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trang tiếp'));
    await tester.pumpAndSettle();
    expect(requests.last.queryParameters['cursor'], 'scan-200');
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Trang tiếp'),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('Web danh mục hiển thị một ký hiệu tiền tệ trên mobile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'rows': [
              {
                'name': 'Áo sơ mi',
                'size': 'M',
                'color': 'Trắng',
                'sku': 'QA-001',
                'price': 150000,
                'quantity': 0,
                'low_stock_threshold': 5,
                'active': 1,
              },
            ],
            'cursor': '',
            'has_more': false,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebCatalogPage(
            api: api,
            storeId: 's1',
            deviceId: 'web',
            userId: 'u1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('QA-001 · 150.000 đ'), findsOneWidget);
    expect(find.text('Tồn 0 · Báo khi còn 5 trở xuống'), findsOneWidget);
    expect(find.textContaining('đ đ'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Web tạo sản phẩm trên mobile, retry giữ cùng UUID/payload và không ghi ledger',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final posts = <Map<String, dynamic>>[];
      final api = CloudApi(
        'https://fixture.test',
        client: MockClient((req) async {
          if (req.method == 'GET') {
            return http.Response(
              '{"rows":[],"cursor":"","has_more":false}',
              200,
            );
          }
          posts.add(jsonDecode(req.body) as Map<String, dynamic>);
          if (posts.length == 1) {
            return http.Response('{"error":"fixture unavailable"}', 503);
          }
          return http.Response(
            jsonEncode({
              'acknowledged': [posts.last['id']],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WebCatalogPage(
              api: api,
              storeId: 's1',
              deviceId: 'web',
              userId: 'u1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm sản phẩm'));
      await tester.pumpAndSettle();
      for (final pair in [
        ('Tên sản phẩm', 'Áo thử'),
        ('Size', 'M'),
        ('Màu', 'Trắng'),
        ('SKU', 'SKU-NEW'),
        ('Lý do thay đổi', 'Tạo sản phẩm thử'),
      ]) {
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == pair.$1,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, pair.$2);
      }
      await tester.tap(find.text('Lưu sản phẩm'));
      await tester.pumpAndSettle();
      expect(posts.length, 1);
      // Chưa rõ máy chủ đã ghi chưa: khóa biểu mẫu, chỉ gửi lại đúng nội dung.
      expect(find.text('Lưu sản phẩm'), findsNothing);
      await tester.tap(find.text('Thử lưu lại'));
      await tester.pumpAndSettle();
      expect(posts.length, 2);
      expect(posts[0], posts[1]);
      expect((posts[0]['records'] as List).map((dynamic r) => r['table']), [
        'products',
        'product_variants',
        'stock_threshold_rules',
      ]);
      expect(find.text('Lưu sản phẩm'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  Map<String, Object?> stored(String size, {String lww = 'v-key'}) => {
    'id': 'id-$size',
    'product_id': 'p1',
    'name': 'Áo sơ mi',
    'category': 'Áo sơ mi',
    'gender': 'Unisex',
    'school_level': 'Tiểu học',
    'school_year': '2026–2027',
    'size': size,
    'color': 'Trắng',
    'unit': 'cái',
    'sku': 'AO-$size',
    'barcode': null,
    'price': 150000,
    'cost': 90000,
    'quantity': 3,
    'low_stock_threshold': 5,
    'active': 1,
    'product_active': 1,
    'version': 4,
    'product_version': 2,
    // Quầy khác vừa lưu bằng máy có đồng hồ nhanh hơn máy này.
    'updated_at': '2099-01-01T00:00:00.000Z',
    'lww_key': '2099-01-01T00:00:00.000Z|web|$lww',
    'product_lww_key': '2098-01-01T00:00:00.000Z|web|p-key',
    'threshold_version': null,
  };
  Future<List<Map<String, dynamic>>> open(
    WidgetTester tester, {
    required List<Uri> gets,
    required http.Response Function(Map<String, dynamic> body) reply,
  }) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final posts = <Map<String, dynamic>>[];
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient((req) async {
        if (req.method == 'GET') {
          gets.add(req.url);
          return http.Response(
            jsonEncode({
              'rows': [stored('M')],
              'cursor': 'c${gets.length}',
              'has_more': true,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        posts.add(jsonDecode(req.body) as Map<String, dynamic>);
        return reply(posts.last);
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebCatalogPage(
            api: api,
            storeId: 's1',
            deviceId: 'web',
            userId: 'u1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return posts;
  }

  http.Response saved(Map<String, dynamic> body) => http.Response(
    jsonEncode({
      'acknowledged': [body['id']],
    }),
    200,
  );
  Future<void> type(WidgetTester tester, String label, String value) async {
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == label,
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, value);
    await tester.pump();
  }

  testWidgets(
    'Thêm nhiều size một lần, mỗi size một mã, rồi hiện ngay hàng mới',
    (tester) async {
      final gets = <Uri>[];
      final posts = await open(tester, gets: gets, reply: saved);
      await tester.tap(find.text('Thêm size/màu'));
      await tester.pumpAndSettle();
      expect(find.text('Mã đang có: AO-M'), findsOneWidget);
      await type(tester, 'Size', 'L, XL , 2/3 tuổi');
      await type(tester, 'SKU', 'AO-');
      expect(
        find.textContaining('L (AO-L), XL (AO-XL), 2/3 tuổi (AO-23TUOI)'),
        findsOneWidget,
      );
      await tester.tap(find.text('Lưu 3 size'));
      await tester.pumpAndSettle();
      final body = posts.single, records = body['records'] as List;
      expect(body['base'], {
        'products': '2098-01-01T00:00:00.000Z|web|p-key',
        'product_variants': null,
        'stock_threshold_rules': null,
      });
      expect(records, hasLength(7));
      final variants = [
        for (final r in records)
          if (r['table'] == 'product_variants') r['row'] as Map,
      ];
      expect(variants.map((v) => v['sku']), ['AO-L', 'AO-XL', 'AO-23TUOI']);
      expect(variants.map((v) => v['id']).toSet(), hasLength(3));
      expect(variants.every((v) => v['color'] == 'Trắng'), isTrue);
      final barcodes = variants.map((v) => '${v['barcode']}').toSet();
      expect(barcodes, hasLength(3));
      for (final code in barcodes) {
        expect(code, matches(r'^2\d{12}$'));
        final sum = [
          for (var i = 0; i < 13; i++) int.parse(code[i]) * (i.isEven ? 1 : 3),
        ].reduce((a, b) => a + b);
        expect(sum % 10, 0);
      }
      expect(gets.last.queryParameters['search'], 'Áo sơ mi');
      expect(gets.last.queryParameters.containsKey('cursor'), isFalse);
      await tester.tap(find.text('Thêm size/màu'));
      await tester.pumpAndSettle();
      await type(tester, 'Size', 'S, s');
      await type(tester, 'SKU', 'AO');
      await tester.tap(find.text('Lưu 2 size'));
      await tester.pumpAndSettle();
      expect(find.textContaining('bị trùng'), findsOneWidget);
      expect(posts, hasLength(1));
      // Mã vạch để trống có nút tạo; đã có mã thì không cho thay nhầm.
      await type(tester, 'Size', 'S');
      await tester.tap(find.byTooltip('Tạo mã vạch'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tạo mã vạch'), findsNothing);
      await type(tester, 'Size', 'S, XS');
      await tester.ensureVisible(find.text('Tự tạo mã vạch cho từng size'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tự tạo mã vạch cho từng size'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu 2 size'));
      await tester.pumpAndSettle();
      expect(
        [
          for (final r in posts.last['records'] as List)
            if (r['table'] == 'product_variants') r['row']['barcode'],
        ],
        [null, null],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sửa ở trang hai gửi phiên bản đang xem, quầy khác vừa sửa thì tải lại đúng trang',
    (tester) async {
      final gets = <Uri>[];
      final posts = await open(
        tester,
        gets: gets,
        reply: (_) =>
            http.Response('{"error":"QA stale","code":"STALE_EDIT"}', 409),
      );
      await tester.tap(find.text('Trang tiếp'));
      await tester.pumpAndSettle();
      expect(gets.last.queryParameters['cursor'], 'c1');
      await tester.tap(find.text('Sửa'));
      await tester.pumpAndSettle();
      await type(tester, 'Lý do thay đổi', 'Đổi giá');
      await tester.tap(find.text('Lưu sản phẩm'));
      await tester.pumpAndSettle();
      final body = posts.single, records = body['records'] as List;
      expect(body['base'], {
        'products': '2098-01-01T00:00:00.000Z|web|p-key',
        'product_variants': '2099-01-01T00:00:00.000Z|web|v-key',
        'stock_threshold_rules': null,
      });
      // Đồng hồ máy này chậm hơn vẫn tạo được phiên bản mới hơn bản đang có.
      for (final r in records.take(2)) {
        expect(
          (r['row']['lww_key'] as String).compareTo(
            '2099-01-01T00:00:00.000Z|web|v-key',
          ),
          greaterThan(0),
        );
      }
      expect(find.text('QA stale'), findsOneWidget);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(gets, hasLength(3));
      expect(gets.last.queryParameters['cursor'], 'c1');
      await tester.tap(find.text('Trang trước'));
      await tester.pumpAndSettle();
      expect(gets.last.queryParameters.containsKey('cursor'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  test('Danh mục xếp size chữ rồi size số, không theo thứ tự tạo', () {
    Map<String, Object?> row(String name, String size, [String? color]) => {
      'name': name,
      'size': size,
      'color': color ?? 'Trắng',
    };
    final sorted = sortByNameVi(
      sortBySize([
        row('Váy', '10'),
        row('Áo sơ mi', '3XL'),
        row('Áo sơ mi', 'L'),
        row('Váy', '8'),
        row('Áo sơ mi', 'm', 'Xanh'),
        row('Áo sơ mi', 'M', 'Đỏ'),
        row('Áo sơ mi', '2XL'),
        row('Áo sơ mi', 'S'),
        row('Áo sơ mi', 'xl'),
        row('Áo sơ mi', 'FS'),
      ]),
    );
    expect(
      [for (final r in sorted) '${r['name']} ${r['size']}'],
      [
        'Áo sơ mi S',
        'Áo sơ mi M',
        'Áo sơ mi m',
        'Áo sơ mi L',
        'Áo sơ mi xl',
        'Áo sơ mi FS',
        'Áo sơ mi 2XL',
        'Áo sơ mi 3XL',
        'Váy 8',
        'Váy 10',
      ],
    );
  });
  testWidgets('Gõ tìm sản phẩm tự tải sau khi ngừng gõ', (tester) async {
    final gets = <Uri>[];
    await open(tester, gets: gets, reply: saved);
    await tester.enterText(find.byType(TextField), 'A');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextField), 'AO');
    await tester.pump(const Duration(milliseconds: 200));
    expect(gets, hasLength(1));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(gets, hasLength(2));
    expect(gets.last.queryParameters['search'], 'AO');
  });
}
