import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_catalog_page.dart';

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
          expect(find.text('Đang lưu…'), findsOneWidget);
          if (back) {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tapAt(const Offset(5, 5));
          }
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('Đang lưu…'), findsOneWidget);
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
      await tester.tap(find.text('Lưu sản phẩm'));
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
}
