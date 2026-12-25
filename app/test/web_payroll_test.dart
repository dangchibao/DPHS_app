import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_payroll_page.dart';

void main() {
  for (final changeMonth in [false, true]) {
    testWidgets(
      'Lịch sử tiếp ${changeMonth ? 'đổi kỳ ẩn nút và không dùng cursor cũ' : 'cùng kỳ giữ cursor'}',
      (tester) async {
        final calls = <Uri>[];
        final api = CloudApi(
          'https://fixture.test',
          client: MockClient((req) async {
            calls.add(req.url);
            final data = req.url.queryParameters.containsKey('employee_id')
                ? {'rows': [], 'cursor': 'old-period-last-id', 'has_more': true}
                : {
                    'employees': [
                      {'id': 'u1', 'display_name': 'QA', 'active': 1},
                    ],
                    'cursor': 'u1',
                    'has_more': false,
                  };
            return http.Response(jsonEncode(data), 200);
          }),
        );
        addTearDown(api.close);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: WebPayrollPage(api: api)),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '2026-11');
        await tester.tap(find.text('Xem kỳ lương'));
        await tester.pumpAndSettle();
        if (changeMonth) {
          await tester.enterText(find.byType(TextField), '2026-10');
          await tester.pumpAndSettle();
          expect(find.text('Lịch sử tiếp'), findsNothing);
          await tester.tap(find.text('Xem kỳ lương'));
        } else {
          await tester.tap(find.text('Lịch sử tiếp'));
        }
        await tester.pumpAndSettle();
        expect(
          calls.last.queryParameters['month'],
          changeMonth ? '2026-10' : '2026-11',
        );
        expect(
          calls.last.queryParameters['cursor'],
          changeMonth ? isNull : 'old-period-last-id',
        );
      },
    );
  }
  testWidgets('Kỳ chưa chốt lương được báo rõ, đổi kỳ thì trở lại lời nhắc', (
    tester,
  ) async {
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient(
        (req) async => http.Response(
          jsonEncode(
            req.url.queryParameters.containsKey('employee_id')
                ? {'rows': [], 'cursor': '', 'has_more': false}
                : {
                    'employees': [
                      {'id': 'u1', 'display_name': 'QA', 'active': 1},
                    ],
                    'cursor': 'u1',
                    'has_more': false,
                  },
          ),
          200,
        ),
      ),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebPayrollPage(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chọn nhân viên và kỳ lương'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2026-11');
    await tester.tap(find.text('Xem kỳ lương'));
    await tester.pumpAndSettle();
    expect(find.text('Kỳ 11/2026 chưa chốt lương'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2026-10');
    await tester.pumpAndSettle();
    expect(find.text('Chọn nhân viên và kỳ lương'), findsOneWidget);
  });
  testWidgets(
    'Web xem lương mobile hiển thị đúng hoa hồng/thưởng và chặn kỳ sai trước API',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var requests = 0;
      final api = CloudApi(
        'https://fixture.test',
        client: MockClient((req) async {
          requests++;
          final data = req.url.queryParameters.containsKey('employee_id')
              ? {
                  'rows': [
                    {
                      'employee_name': 'Nhan vien',
                      'period_start': '2026-11-01',
                      'void_reason': null,
                      'needs_reconcile': 0,
                      'created_at': '2026-12-01',
                      'totals_json': jsonEncode({
                        'base_pay': 200000,
                        'commission_pay': 12345,
                        'bonus_pay': 67890,
                        'total_pay': 280235,
                      }),
                    },
                  ],
                  'cursor': '',
                  'has_more': false,
                }
              : {
                  'employees': [
                    {'id': 'u1', 'display_name': 'Nhan vien', 'active': 1},
                  ],
                  'cursor': 'u1',
                  'has_more': false,
                };
          return http.Response(jsonEncode(data), 200);
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebPayrollPage(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem kỳ lương'));
      await tester.pumpAndSettle();
      expect(find.textContaining('12.345'), findsOneWidget);
      expect(find.textContaining('67.890'), findsOneWidget);
      expect(find.text('Hoa hồng: 12.345 đ'), findsOneWidget);
      expect(find.text('Tổng lương: 280.235 đ'), findsOneWidget);
      expect(find.textContaining('đ đ'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'bad');
      await tester.pump();
      expect(find.text('Tổng lương: 280.235 đ'), findsNothing);
      await tester.tap(find.text('Xem kỳ lương'));
      await tester.pump();
      expect(requests, 2);
      expect(
        find.text('Nhập kỳ lương dạng năm-tháng, ví dụ 2026-11.'),
        findsOneWidget,
      );
    },
  );
}
