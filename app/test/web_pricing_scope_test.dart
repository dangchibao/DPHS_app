import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_pricing_page.dart';

class _PriceApi extends CloudApi {
  _PriceApi() : super('https://fixture.test');
  final saves = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>> send(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    if (path.startsWith('/web/sell/products')) {
      return {
        'rows': [
          {
            'id': 'shirt-m',
            'name': 'Áo sơ mi trắng',
            'sku': 'AT-M',
            'size': 'M',
            'color': 'Trắng',
            'price': 125000,
            'device_quantity': 2,
          },
        ],
      };
    }
    expect(path, '/web/pricing');
    if (body != null) {
      saves.add(body);
      return {'ok': true, 'id': body['rule_id'], 'request_id': body['id']};
    }
    return {
      'rows': [],
      'schools': [
        {'id': 'qa', 'name': 'Tiểu học QA'},
      ],
    };
  }
}

Future<_PriceApi> _editor(WidgetTester t) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1280, 1050);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final api = _PriceApi();
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: WebPricingPage(api: api, canEdit: true)),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text('Tạo mới'));
  await t.pumpAndSettle();
  await t.enterText(find.widgetWithText(TextField, 'Tên'), 'Bảng thử');
  await t.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('Lưu giá theo trường khi ô phần trăm không tồn tại', (t) async {
    final api = await _editor(t);
    await t.tap(find.text('Mọi trường').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Tiểu học QA').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('size-shirt-m')));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Giá riêng'), '115000');
    expect(
      t
          .widget<TextField>(find.widgetWithText(TextField, 'Giá riêng'))
          .controller!
          .text,
      '115.000',
    );
    await t.tap(find.text('Lưu bảng giá'));
    await t.pumpAndSettle();
    expect(api.saves.single['kind'], 'price_list');
    final cfg = api.saves.single['config'] as Map;
    expect(cfg['school_id'], 'qa');
    expect(cfg['prices'], {'shirt-m': 115000});
    expect(cfg.containsKey('value'), isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('Chặn phần trăm sai rồi lưu đúng 12,05% dưới dạng số nguyên', (
    t,
  ) async {
    final api = await _editor(t);
    await t.tap(find.text('Khuyến mãi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Giảm theo %'));
    await t.pumpAndSettle();
    final field = find.widgetWithText(TextField, 'Phần trăm giảm');
    for (final input in ['NaN', '100,01', '12,055', '0', '12,05']) {
      await t.enterText(field, input);
      await t.tap(find.text('Lưu khuyến mãi'));
      await t.pumpAndSettle();
      if (input != '12,05') expect(api.saves, isEmpty);
    }
    expect(api.saves.single['kind'], 'promotion');
    expect(api.saves.single['config'], containsPair('value', 1205));
    expect(t.takeException(), isNull);
  });

  testWidgets('Giảm số tiền giữ nguyên VND và không nhân 100', (t) async {
    final api = await _editor(t);
    await t.tap(find.text('Khuyến mãi'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Số tiền giảm'), '35000');
    await t.tap(find.text('Lưu khuyến mãi'));
    await t.pumpAndSettle();
    expect(api.saves.single['config'], containsPair('value', 35000));
    expect(api.saves.single['config'], containsPair('discount_type', 'fixed'));
  });

  test('Mô tả điều kiện áp dụng của bảng giá/khuyến mãi', () {
    expect(
      ruleScope({
        'config': {
          'school_id': null,
          'customer_kind': null,
          'starts_at': null,
          'ends_at': null,
          'min_quantity': 1,
          'min_total': 0,
          'voucher': '',
        },
      }, {}),
      'Mọi đơn hàng',
    );
    final text = ruleScope(
      {
        'config': {
          'school_id': 's1',
          'customer_kind': 'dealer',
          // 01/12/2026 đến hết 10/12/2026 giờ Việt Nam.
          'starts_at': '2026-11-30T17:00:00.000Z',
          'ends_at': '2026-12-10T17:00:00.000Z',
          'min_quantity': 5,
          'min_total': 0,
          'voucher': 'KM10',
        },
      },
      {'s1': 'Trường Hoa Mai'},
    );
    expect(text, contains('Trường Hoa Mai'));
    expect(text, contains('Đại lý'));
    expect(text, contains('01/12/2026 – 10/12/2026'));
    expect(text, contains('từ 5 món'));
    expect(text, contains('mã KM10'));
  });
}
