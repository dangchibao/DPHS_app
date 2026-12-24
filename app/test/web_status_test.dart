import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/app_version.dart';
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

  test(
    'Bỏ qua thông tin phát hành thiếu, sai định dạng hoặc của ứng dụng khác',
    () {
      const valid = {
        'app_name': 'ngoc_thanh_pos',
        'version': '0.7.1',
        'build_number': '8',
      };
      expect(deployedWebVersion(valid), '0.7.1+8');
      expect(deployedWebVersion({...valid, 'build_number': 8}), '0.7.1+8');
      expect(deployedWebVersion({...valid, 'build_number': null}), isNull);
      expect(deployedWebVersion({...valid, 'app_name': 'khac'}), isNull);
      expect(deployedWebVersion({...valid, 'version': 'lỗi'}), isNull);
      expect(deployedWebVersion({}), isNull);
    },
  );

  testWidgets(
    'Bản đang chạy cũ được nhận ra ngay lần kiểm tra thành công đầu tiên',
    (t) async {
      var checks = 0;
      await t.pumpWidget(
        MaterialApp(
          home: WebStatusFrame(
            initialOnline: true,
            connectivity: (_) => () {},
            versionLoader: () async => ++checks == 1 ? null : '9.9.9+999',
            checkEvery: const Duration(seconds: 5),
            child: const SizedBox(),
          ),
        ),
      );
      await t.pump();
      expect(find.text('Tải lại'), findsNothing);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text('Tải lại'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Phát hiện phiên bản mới và tải lại', (tester) async {
    var version = appVersion;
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
    version = '9.9.9+999';
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(find.textContaining('phiên bản mới'), findsOneWidget);
    await tester.tap(find.text('Tải lại'));
    expect(reloaded, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Cập nhật chờ tất cả giỏ và phiếu hoàn tất, gỡ cảnh báo khi đóng phiên',
    (t) async {
      var version = appVersion, attached = 0, reloaded = 0;
      final state = ValueNotifier<int>(3);
      addTearDown(state.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: WebStatusFrame(
            versionLoader: () async => version,
            checkEvery: const Duration(seconds: 5),
            onReload: () => reloaded++,
            warnBeforeLeave: () {
              attached++;
              return () {
                attached--;
              };
            },
            child: ValueListenableBuilder<int>(
              valueListenable: state,
              builder: (_, mask, _) => WebWorkGuard(
                active: mask.isOdd,
                child: WebWorkGuard(active: mask >= 2, child: const SizedBox()),
              ),
            ),
          ),
        ),
      );
      await t.pump();
      expect(attached, 1);
      version = 'v2';
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.textContaining('Hoàn tất giao dịch'), findsOneWidget);
      state.value = 2;
      await t.pumpAndSettle();
      expect(attached, 1);
      expect(find.text('Tải lại'), findsNothing);
      state.value = 0;
      await t.pumpAndSettle();
      expect(attached, 0);
      await t.tap(find.text('Tải lại'));
      expect(reloaded, 1);
      state.value = 1;
      await t.pumpAndSettle();
      expect(attached, 1);
      await t.pumpWidget(const SizedBox());
      expect(attached, 0);
    },
  );
}
