import 'package:flutter_test/flutter_test.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';

void main() {
  test(
    'Danh sách sản phẩm xếp theo tên không dấu, giữ thứ tự size trong cùng tên',
    () {
      final rows = sortByNameVi([
        {'name': 'Váy xếp ly', 'size': 'M'},
        {'name': 'Áo sơ mi', 'size': 'S'},
        {'name': 'Áo sơ mi', 'size': 'M'},
        {'name': 'Khăn quàng đỏ', 'size': 'FS'},
        {'name': 'Đồng phục thể dục', 'size': 'L'},
      ]);
      expect(
        [for (final r in rows) '${r['name']} ${r['size']}'],
        [
          'Áo sơ mi S',
          'Áo sơ mi M',
          'Đồng phục thể dục L',
          'Khăn quàng đỏ FS',
          'Váy xếp ly M',
        ],
      );
    },
  );

  test('Cận trên số tiền không phải 0 (dịch bit 32-bit trên trình duyệt)', () {
    expect(maxVnd, 4503599627370496);
    expect(500000.clamp(0, maxVnd), 500000);
  });
}
