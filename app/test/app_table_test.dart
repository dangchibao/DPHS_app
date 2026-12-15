import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/ui/widgets.dart';

void main() {
  testWidgets('Dòng nhiều mặt hàng hiện đủ, không bị cắt chiều cao', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(934, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final items = [
      for (var i = 1; i <= 6; i++) 'Áo sơ mi trắng học sinh nam size $i',
    ].join('\n');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppTable(
            columns: const ['Phiếu', 'Tình trạng', 'Hàng'],
            rows: [
              ['Chuyển kho #001', 'Nhận thiếu', items],
              ['Chuyển kho #002', 'Đã nhận đủ', 'Váy'],
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final long = tester.getRect(find.text(items));
    // Dòng sau nằm dưới toàn bộ nội dung dòng trước.
    expect(long.height, greaterThan(64));
    expect(tester.getRect(find.text('Váy')).top, greaterThan(long.bottom));
    expect(tester.getRect(find.text('Nhận thiếu')).right, lessThan(934));
  });
}
