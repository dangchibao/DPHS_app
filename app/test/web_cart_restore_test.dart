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

class _Disk extends CartDisk {
  _Disk(this.data, this.locks);
  final Map<String, String> data;
  final Set<String> locks;
  final remembered = <String, String>{};
  bool blocked = false;
  int? limit;

  _Disk newTab() => _Disk(data, locks);
  @override
  List<String> keys(String prefix) =>
      data.keys.where((s) => s.startsWith(prefix)).toList();
  @override
  String? read(String slot) => data[slot];
  @override
  void write(String slot, String? value) {
    if (value == null) {
      data.remove(slot);
    } else {
      if (limit != null && value.length > limit!) {
        throw StateError('QuotaExceeded');
      }
      data[slot] = value;
    }
  }

  @override
  String? preferred(String prefix) => remembered[prefix];
  @override
  void remember(String prefix, String slot) => remembered[prefix] = slot;
  @override
  Future<void Function()?> acquire(String slot) async {
    if (blocked) throw StateError('Storage is disabled');
    if (!locks.add(slot)) return null;
    return () => locks.remove(slot);
  }
}

Map<String, Object?> _response({
  String user = 'u1',
  String store = 's1',
  int hours = 8,
}) => {
  'user': {'id': user, 'role': 'owner', 'name': 'Chủ QA'},
  'device_id': 'web-qa',
  'store_id': store,
  'expires_at': DateTime.now()
      .toUtc()
      .add(Duration(hours: hours))
      .toIso8601String(),
  'cart_storage_key': 'ef' * 32,
  'cart_key': 'ab' * 32,
};

Future<WebSession> _start(
  _Disk disk, {
  String user = 'u1',
  String store = 's1',
  int hours = 8,
  _Tab? tab,
  bool restoring = false,
}) async {
  final api = CounterApi()..token = 'qa';
  final session = WebSession(api, cartTab: tab ?? _Tab(), cartDisk: disk);
  addTearDown(api.close);
  addTearDown(session.dispose);
  await session.start(
    _response(user: user, store: store, hours: hours),
    restoring: restoring,
  );
  return session;
}

Map<String, Object?> _saved(String id, {bool pending = false}) => {
  'number': 1,
  'drafts': [],
  'current': {
    'id': id,
    'lines': [
      {'quantity': 2},
    ],
  },
  if (pending) 'pending': {'id': id},
};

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
  testWidgets(
    'Giỏ đã lưu cho phép đổi quầy sau khi tab kia đóng, giữ nguyên cả hai đơn',
    (t) async {
      final disk = _Disk({}, {});
      final first = await _start(disk);
      final a = first.api as CounterApi;
      await mount(t, WebPosPage(api: a, cache: first.carts));
      await scan(t, 'A');
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      final second = await _start(disk.newTab());
      final b = second.api as CounterApi;
      await mount(t, WebPosPage(api: b, cache: second.carts));
      await scan(t, 'B');
      await t.pumpAndSettle();
      Future<void> pickOther() async {
        await t.tap(find.text('Giỏ đã lưu'));
        await t.pumpAndSettle();
        await t.tap(find.textContaining('Quầy đã lưu ·'));
        await t.pumpAndSettle();
        await t.pump(const Duration(milliseconds: 600));
        await t.pumpAndSettle();
      }

      await pickOther();
      expect(find.textContaining('đang mở ở tab khác'), findsOneWidget);
      expect(find.text('Áo B'), findsOneWidget);
      first.carts!.close(clear: false);
      b.price.complete({
        'quote': {'subtotal': 100000, 'total': 100000},
      });
      await pickOther();
      expect(find.text('Áo A'), findsOneWidget);
      expect(find.text('Áo B'), findsNothing);
      await pickOther();
      expect(find.text('Áo B'), findsOneWidget);
      expect(disk.data, hasLength(2));
      expect(b.orders, isEmpty);
      expect(b.quotes, 2);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Đơn chưa xác nhận qua phiên mới chỉ gửi khi thu ngân chọn thử lại',
    (t) async {
      final disk = _Disk({}, {});
      final first = await _start(disk);
      final a = first.api as CounterApi;
      a.retry = true;
      await mount(t, WebPosPage(api: a, cache: first.carts));
      await scan(t, 'A');
      await t.pumpAndSettle();
      await t.tap(find.text('200.000'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Thanh toán 100.000'));
      await t.pumpAndSettle();
      expect(a.orders, hasLength(1));
      await t.pumpWidget(const SizedBox.shrink());
      first.invalidate('Hết phiên');
      final second = await _start(disk.newTab(), hours: 12);
      final b = second.api as CounterApi;
      await mount(t, WebWorkspace(session: second));
      expect(second.checkoutUnconfirmed, isTrue);
      expect(b.orders, isEmpty);
      expect(b.quotes, 0);
      expect(find.textContaining('Đừng thu tiền lần nữa'), findsOneWidget);
      await t.tap(find.text('Thử lại cùng đơn'));
      await t.pumpAndSettle();
      expect(b.orders.single, a.orders.single);
      expect(disk.data, isEmpty);
      expect(find.text('Đã bán xong'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  test('Quầy mở lại sau khi trình duyệt đóng và phiên hết hạn chỉ cho đúng người và cửa hàng', () async {
    final disk = _Disk({}, {});
    final first = await _start(disk);
    expect(first.carts!.persistent, isTrue);
    final data = _saved('customer-fixture');
    expect(first.carts!.save(data), isTrue);
    final saved = disk.data.values.single;
    expect(saved, isNot(contains('customer-fixture')));
    expect(saved, isNot(contains('ef' * 32)));
    first.invalidate('Hết phiên');
    expect(disk.locks, isEmpty);
    final user = await _start(disk.newTab(), user: 'u2');
    final store = await _start(disk.newTab(), store: 's2');
    expect(user.carts!.hasSaved, isFalse);
    expect(store.carts!.hasSaved, isFalse);
    expect(disk.data.values.single, saved);
    final next = await _start(disk.newTab(), hours: 12);
    expect(next.carts!.takeInitial()!['current'], data['current']);
    await next.logout();
    expect(disk.data, isEmpty);
  });

  test(
    'Hai tab không ghi đè, mở lại ưu tiên đơn chờ và không làm mất quầy kia',
    () async {
      final disk = _Disk({}, {});
      final a = (await _start(disk)).carts!;
      a.save(_saved('A', pending: true));
      final b = (await _start(disk.newTab())).carts!;
      expect(b.hasSaved, isFalse);
      expect(await b.selectCounter(b.otherCounters().single.slot), isFalse);
      b.save(_saved('B'));
      expect(disk.data, hasLength(2));
      a.close(clear: false);
      b.close(clear: false);
      expect(disk.locks, isEmpty);
      final reopened = (await _start(disk.newTab())).carts!;
      expect(reopened.takeInitial()!['pending'], {'id': 'A'});
      reopened.save(null);
      final other = reopened.otherCounters().single;
      expect(other.units, 2);
      expect(await reopened.selectCounter(other.slot), isTrue);
      expect(reopened.takeInitial()!['current'], _saved('B')['current']);
      expect(disk.data, hasLength(1));
      reopened.save(null);
      expect(disk.data, isEmpty);
    },
  );

  test('F5 ưu tiên giỏ của đúng tab khi quầy khác đã đóng. Không mở lại bản đã thanh toán', () async {
    final disk = _Disk({}, {});
    final a = (await _start(disk)).carts!;
    a.save(_saved('A'));
    final b = (await _start(disk.newTab())).carts!;
    b.save(_saved('B', pending: true));
    a.close(clear: false);
    b.close(clear: false);
    final same = (await _start(disk, restoring: true)).carts!;
    expect(same.takeInitial()!['current'], _saved('A')['current']);
    final slot = same.otherCounters().single.slot;
    disk.data.remove(slot);
    expect(await same.selectCounter(slot), isFalse);
    expect(disk.data, hasLength(1));
    expect(disk.locks, hasLength(1));
  });

  test(
    'Nâng cấp giỏ F5 cũ an toàn, không mất bản trong tab khi thiếu Web Locks',
    () async {
      final disk = _Disk({}, {});
      final tab = _Tab();
      final response = _response();
      final api = CounterApi()..token = 'qa';
      addTearDown(api.close);
      final old = WebSession(api, cartTab: tab)..accept(response);
      old.carts!.save(_saved('old'));
      old.dispose();
      final legacyData = tab.value;
      final session = WebSession(api, cartTab: tab, cartDisk: disk);
      addTearDown(session.dispose);
      disk.blocked = true;
      await session.start(response, restoring: true);
      expect(session.carts!.persistent, isFalse);
      expect(tab.value, legacyData);
      disk.blocked = false;
      await session.start(response, restoring: true);
      expect(session.carts!.persistent, isTrue);
      expect(tab.value, isNull);
      expect(
        session.carts!.takeInitial()!['current'],
        _saved('old')['current'],
      );
      expect(disk.data, hasLength(1));
    },
  );

  testWidgets(
    'Đóng trình duyệt rồi đăng nhập lại lấy cả giỏ đang bán và giỏ đã cất',
    (t) async {
      final disk = _Disk({}, {});
      final first = await _start(disk);
      final firstApi = first.api as CounterApi;
      await mount(t, WebPosPage(api: firstApi, cache: first.carts));
      await scan(t, 'A');
      await t.pumpAndSettle();
      expect(
        find.textContaining('Đã lưu trên trình duyệt này'),
        findsOneWidget,
      );
      await t.tap(find.text('Cất giỏ'));
      await t.pumpAndSettle();
      await scan(t, 'B');
      await t.pumpAndSettle();
      await t.tap(find.text('200.000'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      first.carts!.close(clear: false);
      final next = await _start(disk.newTab(), hours: 12);
      final api = next.api as CounterApi;
      api.price.complete({
        'quote': {'total': 100000, 'subtotal': 100000},
      });
      await mount(t, WebWorkspace(session: next));
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();
      expect(find.text('Áo B'), findsOneWidget);
      expect(find.text('Giỏ tạm (1)'), findsOneWidget);
      expect(
        t
            .widget<TextField>(find.widgetWithText(TextField, 'Khách đưa'))
            .controller!
            .text,
        '200.000',
      );
      expect(api.orders, isEmpty);
      await t.tap(find.text('Giỏ tạm (1)'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Giỏ 1 · Khách lẻ'));
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();
      expect(find.text('Áo A'), findsOneWidget);
      expect(api.orders, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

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

  testWidgets(
    'Hết chỗ khi bán tiếp vẫn mở được giỏ đã cất sau khi đóng trình duyệt',
    (t) async {
      final disk = _Disk({}, {});
      final first = await _start(disk);
      final api = first.api as CounterApi;
      await mount(t, WebPosPage(api: api, cache: first.carts));
      await scan(t, 'A');
      await t.pumpAndSettle();
      await t.tap(find.text('Cất giỏ'));
      await t.pumpAndSettle();
      disk.limit = disk.data.values.single.length + 60;
      await scan(t, 'B');
      await t.pumpAndSettle();
      expect(find.textContaining('Không lưu được giỏ'), findsOneWidget);
      expect(find.text('Thử lưu giỏ'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      first.carts!.close(clear: false);
      final next = await _start(disk.newTab(), hours: 12);
      final nextApi = next.api as CounterApi;
      await mount(t, WebPosPage(api: nextApi, cache: next.carts));
      await t.pumpAndSettle();
      expect(find.text('Giỏ tạm (1)'), findsOneWidget);
      expect(find.text('Giỏ hàng (0)'), findsOneWidget);
      expect(
        find.textContaining('Chỉ khôi phục được một phần'),
        findsOneWidget,
      );
      expect(nextApi.orders, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  test('Không khôi phục nhầm giỏ đã mở, giữ những giỏ vẫn cất khi lần ghi lớn bị từ chối', () async {
    final disk = _Disk({}, {});
    final session = await _start(disk);
    final cache = session.carts!;
    final a = {'id': 'a'}, b = {'id': 'b'};
    expect(
      cache.save({
        'number': 2,
        'drafts': [a, b],
      }),
      isTrue,
    );
    disk.limit = disk.data.values.single.length + 32;
    expect(
      cache.save({
        'number': 3,
        'drafts': [
          b,
          {'id': 'c', 'name': 'X' * 500},
        ],
        'current': a,
      }),
      isFalse,
    );
    cache.close(clear: false);
    final next = await _start(disk.newTab());
    final data = next.carts!.takeInitial()!;
    expect(data['drafts'], [b]);
    expect(data['current'], isNull);
    expect(data['incomplete'], true);
  });

  testWidgets('Bỏ qua từng giỏ tạm bị lỗi thay vì xóa cả quầy', (t) async {
    final tab = _Tab();
    final api = CounterApi();
    await mount(t, WebPosPage(api: api, cache: _cache(tab)));
    await scan(t, 'A');
    await t.pumpAndSettle();
    await t.tap(find.text('Cất giỏ'));
    await t.pumpAndSettle();
    final cache = _cache(tab);
    final data = cache.takeInitial()!;
    (data['drafts'] as List).insert(0, {'id': 'invalid'});
    expect(cache.save(data), isTrue);
    await _reload(t, api, tab);
    expect(find.text('Giỏ tạm (1)'), findsOneWidget);
    expect(find.textContaining('Chỉ khôi phục được một phần'), findsOneWidget);
    expect(api.orders, isEmpty);
  });

  test(
    'Không xóa đơn chờ đã lưu khi hết chỗ, không mở lại đơn sau xác nhận',
    () async {
      final disk = _Disk({}, {});
      final first = await _start(disk);
      final sale = _saved('qa', pending: true);
      expect(first.carts!.save(sale), isTrue);
      disk.limit = 0;
      expect(first.carts!.save(sale), isFalse);
      first.carts!.close(clear: false);
      final next = await _start(disk.newTab());
      expect(next.carts!.takeInitial()!['pending'], sale['pending']);
      expect(next.carts!.save(null), isTrue);
      next.carts!.close(clear: false);
      final last = await _start(disk.newTab());
      expect(last.carts!.takeInitial(), isNull);
    },
  );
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
    await t.tap(find.text('Thử lưu giỏ'));
    await t.pumpAndSettle();
    expect(find.textContaining('Không lưu được giỏ'), findsNothing);
    expect(api.orders, isEmpty);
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
