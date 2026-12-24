import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_cart_cache.dart';
import 'package:ngoc_thanh_pos/features/web/web_pos_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_session.dart';
import 'package:ngoc_thanh_pos/features/web/web_shell.dart';

import 'web_counter_test.dart' show CounterApi, item, mount, scan;

class _Tab implements CartTab {
  String? value;
  bool full = false;
  @override
  String? read() => value;
  @override
  void write(String? data) {
    if (full && data != null) throw StateError('QuotaExceeded');
    value = data;
  }
}

WebCartCache _cache(_Tab tab, {String? key, List<String>? scope}) =>
    WebCartCache(
      tab: tab,
      key: key ?? 'ab' * 32,
      scope: scope ?? ['https://qa.test', 's1', 'w1', 'u1', 'owner', '8h'],
      restoring: true,
    );

Future<void> _reload(WidgetTester t, CounterApi api, _Tab tab) async {
  await t.pumpWidget(const SizedBox.shrink());
  await mount(t, WebPosPage(api: api, cache: _cache(tab)));
  await t.pump(const Duration(milliseconds: 500));
  await t.pumpAndSettle();
}

void main() {
  test(
    'Kho giỏ mã hóa tách tab, khóa, người, quầy, cửa hàng, vai trò và phiên',
    () {
      final tab = _Tab();
      final other = _Tab();
      final cache = _cache(tab);
      final data = {'name': 'Tên khách thử', 'phone': '0987654321'};
      expect(cache.save(data), isTrue);
      final raw = tab.value!;
      expect(raw, isNot(contains('0987654321')));
      expect(raw, isNot(contains('ab' * 32)));
      expect(_cache(other).hasSaved, isFalse);
      expect(_cache(tab).takeInitial(), data);
      expect(cache.save(data), isTrue);
      expect(tab.value, isNot(raw));
      for (var index = 0; index < 6; index++) {
        final scope = ['https://qa.test', 's1', 'w1', 'u1', 'owner', '8h'];
        scope[index] = 'khác';
        final copy = _Tab()..value = raw;
        final checked = _cache(copy, scope: scope);
        expect(checked.takeInitial(), isNull);
        expect(checked.restoreFailed, isTrue);
        expect(copy.value, isNull);
      }
      expect(_cache(tab, key: 'cd' * 32).takeInitial(), isNull);
      expect(tab.value, isNull);
      tab.value = 'không hợp lệ';
      expect(_cache(tab).restoreFailed, isTrue);
      expect(tab.value, isNull);
    },
  );

  test(
    'Đổi tài khoản, đăng xuất hoặc hết phiên xóa giỏ và chặn ghi muộn',
    () async {
      final tab = _Tab();
      final api = CounterApi()..token = 'qa';
      final s = WebSession(api, cartTab: tab);
      addTearDown(s.dispose);
      addTearDown(api.close);
      final response = {
        'user': {'id': 'u1', 'name': 'Chủ', 'role': 'owner'},
        'store_id': 's1',
        'device_id': 'w1',
        'cart_key': 'ac' * 32,
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      };
      s.accept(response);
      final old = s.carts!;
      old.save({'number': 1});
      expect(tab.value, isNotNull);
      s.invalidate('Hết phiên');
      expect(tab.value, isNull);
      api.token = 'qa2';
      s.accept(response);
      s.carts!.save({'number': 2});
      expect(old.save({'number': 1}), isFalse);
      expect(tab.value, isNotNull);
      await s.logout();
      expect(tab.value, isNull);
      tab.value = 'giỏ cũ';
      api.token = 'qa3';
      s.accept(response);
      expect(tab.value, isNull);
    },
  );

  testWidgets(
    'F5 mở lại quầy có giỏ dù chủ mặc định vào Tổng quan và bearer đổi',
    (t) async {
      final tab = _Tab();
      final api = CounterApi()..token = 'first';
      final response = {
        'user': {'id': 'u1', 'name': 'Chủ QA', 'role': 'owner'},
        'store_id': 's1',
        'device_id': 'w1',
        'cart_key': 'ab' * 32,
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      };
      final first = WebSession(api, cartTab: tab)..accept(response);
      await mount(t, WebPosPage(api: api, cache: first.carts));
      await scan(t, 'A');
      await t.pumpAndSettle();
      await t.tap(find.text('Cất giỏ'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      first.dispose();
      api.token = 'second';
      final next = WebSession(api, cartTab: tab)
        ..accept(response, restoring: true);
      addTearDown(next.dispose);
      addTearDown(api.close);
      await mount(t, WebWorkspace(session: next));
      expect(find.text('Giỏ hàng (0)'), findsOneWidget);
      expect(find.text('Giỏ tạm (1)'), findsOneWidget);
      expect(find.textContaining('Đã khôi phục 1 giỏ tạm'), findsOneWidget);
      expect(api.orders, isEmpty);
      expect(api.quotes, 0);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'F5 giữ giỏ đã cất, thông tin khách, tiền và báo lại giá giỏ đang bán',
    (t) async {
      final tab = _Tab();
      final api = CounterApi();
      await mount(t, WebPosPage(api: api, cache: _cache(tab)));
      await scan(t, 'A');
      await t.pumpAndSettle();
      await t.tap(find.text('200.000'));
      await t.pumpAndSettle();
      await t.tap(find.text('Thêm khách hàng'));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'Tên khách hàng (tùy chọn)'),
        'Lan QA',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Số điện thoại'),
        '0901234567',
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Cất giỏ'));
      await t.pumpAndSettle();
      await scan(t, 'B');
      await t.pumpAndSettle();
      final saved = tab.value!;
      expect(saved, isNot(contains('Lan QA')));
      api.price.complete({
        'quote': {
          'subtotal': 125000,
          'total': 125000,
          'variants': [
            {...item('B'), 'price': 125000, 'device_quantity': 1},
          ],
        },
      });
      await _reload(t, api, tab);
      expect(api.orders, isEmpty);
      expect(api.quotes, 1);
      expect(find.text('Áo B'), findsOneWidget);
      expect(find.textContaining('Giá đã thay đổi'), findsOneWidget);
      expect(find.textContaining('Thanh toán 125.000'), findsOneWidget);
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.add_circle_outline),
            )
            .onPressed,
        isNull,
      );
      await t.tap(find.text('Giỏ tạm (1)'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Giỏ 1 · Lan QA'));
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();
      expect(find.text('Lan QA'), findsOneWidget);
      expect(find.text('0901234567'), findsOneWidget);
      expect(find.text('Áo A'), findsOneWidget);
      expect(
        t
            .widget<TextField>(find.widgetWithText(TextField, 'Khách đưa'))
            .controller!
            .text,
        '200.000',
      );
      expect(api.orders, isEmpty);
      await t.tap(find.textContaining('Thanh toán 125.000'));
      await t.pumpAndSettle();
      expect(api.orders.single['phone'], '0901234567');
      expect(api.orders.single['received'], 200000);
      expect(find.text('Đã bán xong'), findsOneWidget);
      // F5 ngay khi biên nhận còn hiện. Chỉ giỏ B được giữ.
      await _reload(t, api, tab);
      expect(find.text('Giỏ hàng (0)'), findsOneWidget);
      expect(find.text('Giỏ tạm (1)'), findsOneWidget);
      await t.tap(find.text('Giỏ tạm (1)'));
      await t.pumpAndSettle();
      expect(find.textContaining('Giỏ 2 · Khách lẻ'), findsOneWidget);
      expect(find.textContaining('Lan QA'), findsNothing);
      expect(api.orders, hasLength(1));
    },
  );

  testWidgets('Giỏ sau F5 thiếu tồn giữ nguyên số món và chặn thanh toán', (
    t,
  ) async {
    final tab = _Tab();
    final api = CounterApi();
    await mount(t, WebPosPage(api: api, cache: _cache(tab)));
    await scan(t, 'A');
    await scan(t, 'A');
    await t.pumpAndSettle();
    await _reload(t, api, tab);
    expect(api.quotes, 1);
    api.price.completeError(
      const CloudError(409, 'STOCK_CONFLICT', 'Quầy chỉ còn 1 áo M.'),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Quầy chỉ còn 1 áo M'), findsOneWidget);
    expect(find.text('Tính lại giá'), findsOneWidget);
    expect(find.textContaining('Thanh toán '), findsNothing);
    expect(find.text('Giỏ hàng (2)'), findsOneWidget);
    expect(tab.value, isNotNull);
    expect(api.orders, isEmpty);
    await t.tap(find.byTooltip('Bớt 1'));
    await t.pumpAndSettle();
    final next = CounterApi();
    next.price.complete({
      'quote': {'subtotal': 100000, 'total': 100000},
    });
    await _reload(t, next, tab);
    expect(find.text('Giỏ hàng (1)'), findsOneWidget);
    expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
    expect(next.orders, isEmpty);
  });

  testWidgets('Giữ khoản giảm và tiền khách đã đưa sau nhiều lần F5', (
    t,
  ) async {
    final tab = _Tab();
    final api = CounterApi();
    await mount(t, WebPosPage(api: api, cache: _cache(tab)));
    await scan(t, 'A');
    await t.pumpAndSettle();
    await t.tap(find.text('Ưu đãi'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Giảm giá'), '15000');
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Khách đưa'), '90000');
    await t.pumpAndSettle();
    api.price.complete({
      'quote': {'subtotal': 100000, 'total': 85000, 'manual_discount': 15000},
    });
    await _reload(t, api, tab);
    await _reload(t, api, tab);
    expect(api.orders, isEmpty);
    expect(api.quotes, 2);
    expect(find.text('5.000 đ'), findsOneWidget);
    await t.tap(find.text('Thanh toán 85.000 đ'));
    await t.pumpAndSettle();
    expect(api.orders.single['manual_discount'], 15000);
    expect(api.orders.single['received'], 90000);
    expect(tab.value, isNull);
  });

  for (final waiting in [true, false]) {
    testWidgets(
      'F5 khi ${waiting ? "đang gửi" : "mất phản hồi"} giữ đúng mã, không tự thu lại',
      (t) async {
        final tab = _Tab();
        final api = CounterApi()..retry = !waiting;
        if (waiting) api.pendingPayment = Completer<void>();
        await mount(t, WebPosPage(api: api, cache: _cache(tab)));
        await scan(t, 'A');
        await t.pumpAndSettle();
        await t.tap(find.text('200.000'));
        await t.pumpAndSettle();
        await t.tap(find.textContaining('Thanh toán 100.000'));
        await t.pump();
        if (!waiting) await t.pumpAndSettle();
        expect(api.orders, hasLength(1));
        await _reload(t, api, tab);
        api.pendingPayment?.complete();
        await t.pumpAndSettle();
        expect(api.orders, hasLength(1));
        expect(api.quotes, 0);
        expect(find.textContaining('Đừng thu tiền lần nữa'), findsOneWidget);
        expect(find.text('Thử lại cùng đơn'), findsOneWidget);
        await t.tap(find.text('Thử lại cùng đơn'));
        await t.pumpAndSettle();
        expect(api.orders, hasLength(2));
        expect(api.orders.last, api.orders.first);
        expect(find.text('Đã bán xong'), findsOneWidget);
        expect(tab.value, isNull);
        await _reload(t, api, tab);
        expect(find.text('Giỏ hàng (0)'), findsOneWidget);
        expect(api.orders, hasLength(2));
      },
    );
  }

  testWidgets('Xóa giỏ xóa bản trong tab, hết chỗ lưu cảnh báo và bỏ bản cũ', (
    t,
  ) async {
    final tab = _Tab();
    final api = CounterApi();
    await mount(t, WebPosPage(api: api, cache: _cache(tab)));
    await scan(t, 'A');
    await t.pumpAndSettle();
    expect(tab.value, isNotNull);
    tab.full = true;
    await scan(t, 'B');
    await t.pumpAndSettle();
    expect(tab.value, isNull);
    expect(find.textContaining('Không lưu được giỏ'), findsOneWidget);
    expect(find.text('Giỏ hàng (2)'), findsOneWidget);
    tab.full = false;
    await scan(t, 'B');
    await t.pumpAndSettle();
    expect(tab.value, isNotNull);
    await t.tap(find.text('Xóa giỏ'));
    await t.pumpAndSettle();
    await t.tap(find.text('Xóa giỏ').last);
    await t.pumpAndSettle();
    expect(tab.value, isNull);
    await _reload(t, api, tab);
    expect(find.text('Giỏ hàng (0)'), findsOneWidget);
    expect(api.orders, isEmpty);
  });
}
