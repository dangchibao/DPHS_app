import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/audit/cloud_audit_page.dart';

void main() {
  testWidgets('Trang nhật ký mới trở về đầu danh sách sau khi cuộn cuối', (
    tester,
  ) async {
    var reads = 0;
    final api = CloudApi(
      'https://fixture.test',
      client: MockClient((req) async {
        if (req.url.path == '/audit/options') {
          return http.Response(
            jsonEncode({
              'stores': [
                {'id': 's1', 'code': 'CN01', 'name': 'QA'},
              ],
              'can_all_stores': true,
            }),
            200,
          );
        }
        final start = reads++ * 50;
        return http.Response(
          jsonEncode({
            'rows': [
              for (var n = start; n < start + 50; n++)
                {
                  'id': 'row-$n',
                  'action': 'SIZE_RULE_SAVE',
                  'entity_id': 'target-$n',
                  'store_id': 's1',
                  'client_time': '2026-11-23T17:15:00Z',
                  'user_id': 'u1',
                  'device_id': 'd1',
                  'reason': 'QA',
                  'changes_json': '{}',
                },
            ],
            'cursor': 'page-$reads',
            'has_more': reads < 2,
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CloudAuditPage(api: api, storeId: 's1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -12000));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Trang tiếp'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Trang tiếp'));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('Cập nhật bảng size · target-50'), findsOneWidget);
    expect(find.textContaining('24/11/2026 00:15'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  for (final changeFilter in [false, true]) {
    testWidgets(
      'Cursor nhật ký ${changeFilter ? 'đổi bộ lọc' : 'giữ bộ lọc'}',
      (tester) async {
        final calls = <Uri>[];
        final api = CloudApi(
          'https://fixture.test',
          client: MockClient((req) async {
            final Map<String, Object?> data;
            if (req.url.path == '/audit/options') {
              data = {
                'stores': [
                  {'id': 's1', 'code': 'CN01', 'name': 'QA'},
                ],
                'can_all_stores': true,
              };
            } else {
              calls.add(req.url);
              data = {
                'rows': [],
                'cursor': '["s1","time","last"]',
                'has_more': true,
              };
            }
            return http.Response(
              jsonEncode(data),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        addTearDown(api.close);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CloudAuditPage(api: api, storeId: 's1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (changeFilter) {
          await tester.enterText(
            find.widgetWithText(TextField, 'ID chứng từ/đối tượng'),
            'new-target',
          );
        }
        await tester.scrollUntilVisible(
          find.text('Trang tiếp'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Trang tiếp'));
        await tester.pumpAndSettle();
        expect(
          calls.last.queryParameters['entity_id'],
          changeFilter ? 'new-target' : '',
        );
        expect(
          calls.last.queryParameters['cursor'],
          changeFilter ? isNull : '["s1","time","last"]',
        );
      },
    );
  }
  testWidgets(
    'Nhật ký cloud mobile lọc cửa hàng, xem nội dung và chuyển cursor rỗng',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var reads = 0;
      String? scope;
      final api = CloudApi(
        'https://fixture.test',
        client: MockClient((req) async {
          if (req.url.path == '/audit/options') {
            return http.Response(
              jsonEncode({
                'stores': [
                  {'id': 's1', 'code': 'CN01', 'name': 'Cửa hàng 1'},
                  {'id': 's2', 'code': 'CN02', 'name': 'Cửa hàng 2'},
                ],
                'can_all_stores': true,
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          reads++;
          scope = req.url.queryParameters['store'];
          if (reads == 1) {
            return http.Response(
              jsonEncode({
                'rows': [],
                'cursor': '["s1","t","id"]',
                'has_more': true,
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          expect(req.url.queryParameters['cursor'], '["s1","t","id"]');
          return http.Response(
            jsonEncode({
              'rows': [
                {
                  'id': 'a1',
                  'action': 'STOCK_ADJUST',
                  'entity_id': 'v1',
                  'store_id': 's1',
                  'client_time': '2026-11-17T00:00:00Z',
                  'user_id': 'u1',
                  'device_id': 'd1',
                  'reason': 'Kiểm kho thử',
                  'changes_json': '{"quantity":2}',
                },
              ],
              'cursor': 'end',
              'has_more': false,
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
            body: CloudAuditPage(api: api, storeId: 's1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        scope,
        's1',
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data)
            .join(' | '),
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Trang tiếp'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Trang tiếp'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('Điều chỉnh tồn kho'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Điều chỉnh tồn kho'), findsOneWidget);
      await tester.ensureVisible(find.textContaining('Điều chỉnh tồn kho'));
      await tester.tap(find.textContaining('Điều chỉnh tồn kho'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kiểm kho thử'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(reads, 2);
    },
  );
}
