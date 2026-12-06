import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/friendly_error.dart';
import 'package:ngoc_thanh_pos/features/web/web_status.dart';

void main() {
  test('Lỗi mạng hiển thị câu dễ hiểu', () {
    expect(
      friendlyError(http.ClientException('XMLHttpRequest error.')),
      networkErrorMessage,
    );
    expect(friendlyError(TimeoutException('x')), networkErrorMessage);
    expect(friendlyError(StateError('Hết hạn')), 'Hết hạn');
  });

  testWidgets('Báo mất mạng, có mạng lại thì ẩn', (tester) async {
    late void Function(bool) emit;
    await tester.pumpWidget(
      MaterialApp(
        home: WebStatusFrame(
          initialOnline: true,
          connectivity: (cb) {
            emit = cb;
            return () {};
          },
          child: const Text('nội dung'),
        ),
      ),
    );
    expect(find.textContaining('Mất kết nối mạng'), findsNothing);
    emit(false);
    await tester.pump();
    expect(find.textContaining('Mất kết nối mạng'), findsOneWidget);
    expect(find.text('nội dung'), findsOneWidget);
    emit(true);
    await tester.pump();
    expect(find.textContaining('Mất kết nối mạng'), findsNothing);
  });

  testWidgets('Phát hiện phiên bản mới và tải lại', (tester) async {
    var version = '0.7.0+7';
    var reloaded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: WebStatusFrame(
          initialOnline: true,
          connectivity: (_) => () {},
          versionLoader: () async => version,
          checkEvery: const Duration(minutes: 1),
          onReload: () => reloaded = true,
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('phiên bản mới'), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    expect(find.textContaining('phiên bản mới'), findsNothing);
    version = '0.7.1+8';
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(find.textContaining('phiên bản mới'), findsOneWidget);
    await tester.tap(find.text('Tải lại'));
    expect(reloaded, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
