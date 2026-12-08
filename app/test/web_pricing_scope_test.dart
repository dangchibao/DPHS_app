import 'package:flutter_test/flutter_test.dart';
import 'package:ngoc_thanh_pos/features/web/web_pricing_page.dart';

void main() {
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
