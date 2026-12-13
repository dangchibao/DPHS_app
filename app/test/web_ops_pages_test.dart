import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_debts_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_pos_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_returns_page.dart';

class _FakeApi extends CloudApi {
  _FakeApi(this.handler) : super('https://fixture.test');
  final FutureOr<Map<String, Object?>> Function(
    String path,
    Map<String, Object?>? body,
  )
  handler;
  final calls = <(String, Map<String, Object?>?)>[];
  @override
  Future<Map<String, Object?>> send(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    calls.add((path, body));
    return handler(path, body);
  }
}

Future<void> _wide(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'Bán hàng Web: thêm hàng, giảm giá, bán nợ cần khách rồi thanh toán',
    (tester) async {
      await _wide(tester);
      final api = _FakeApi((path, body) {
        if (path.startsWith('/web/sell/products')) {
          return {
            'rows': [
              {
                'id': 'v1',
                'sku': 'AO-01',
                'name': 'Áo sơ mi',
                'size': 'M',
                'color': 'Trắng',
                'price': 100000,
                'device_quantity': 10,
                'reserved_quantity': 0,
              },
            ],
          };
        }
        if (path.startsWith('/web/customers')) return {'rows': []};
        if (path == '/web/sell/checkout') {
          return {
            'document_id': body!['id'],
            'code': 'HD-CN01-WEB-20261206-001',
            'total': 190000,
            'paid': 190000,
            'debt': 0,
            'change': 10000,
          };
        }
        throw StateError('Không mong đợi $path');
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebPosPage(api: api)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Áo sơ mi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thêm 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('200.000'), findsWidgets);
      await tester.enterText(
        find.widgetWithText(TextField, 'Giảm giá'),
        '10000',
      );
      await tester.pumpAndSettle();
      // Khách đưa thiếu thì phải có khách để ghi nợ.
      await tester.enterText(
        find.widgetWithText(TextField, 'Khách đưa'),
        '100000',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Thanh toán và ghi nợ'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Khách còn nợ 90.000'), findsOneWidget);
      expect(
        api.calls.where((c) => c.$1 == '/web/sell/checkout'),
        isEmpty,
        reason: 'Chưa có khách thì không gửi đơn nợ lên máy chủ',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Khách đưa'),
        '200000',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Thanh toán 190.000'));
      await tester.pumpAndSettle();
      final sent = api.calls
          .singleWhere((c) => c.$1 == '/web/sell/checkout')
          .$2!;
      expect(sent['items'], [
        {'variant_id': 'v1', 'quantity': 2},
      ]);
      expect(sent['manual_discount'], 10000);
      expect(sent['received'], 200000);
      expect(sent['method'], 'cash');
      expect(find.text('HD-CN01-WEB-20261206-001'), findsOneWidget);
      expect(find.textContaining('10.000'), findsWidgets);
      await tester.tap(find.text('Bán đơn mới'));
      await tester.pumpAndSettle();
      expect(
        find.text('Bấm một sản phẩm trong danh sách để thêm vào giỏ.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Thu nợ Web: chọn hóa đơn, thu một phần và báo số còn nợ', (
    tester,
  ) async {
    await _wide(tester);
    final api = _FakeApi((path, body) {
      if (path.startsWith('/web/debts?customer_id')) {
        return {
          'rows': [
            {
              'id': 'd1',
              'code': 'HD-001',
              'total': 300000,
              'outstanding': 200000,
              'issued_at': '2026-12-01T03:00:00.000Z',
              'due_date': '2027-01-01',
            },
          ],
        };
      }
      if (path.startsWith('/web/debts')) {
        if (body != null) {
          expect(body['document_id'], 'd1');
          expect(body['amount'], 50000);
          return {'ok': true, 'remaining': 150000};
        }
        return {
          'rows': [
            {'id': 'c1', 'name': 'Cô Mai', 'phone': '0988', 'debt': 200000},
          ],
        };
      }
      throw StateError('Không mong đợi $path');
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebDebtsPage(api: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cô Mai'), findsOneWidget);
    await tester.tap(find.text('Cô Mai'));
    await tester.pumpAndSettle();
    expect(find.textContaining('HD-001'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Số tiền thu'),
      '50000',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Thu tiền'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã thu 50.000'), findsOneWidget);
    expect(api.calls.where((c) => c.$2 != null), hasLength(1));
  });

  testWidgets('Bỏ món đang chờ báo giá không được hiện lại số tiền hoàn cũ', (
    t,
  ) async {
    await _wide(t);
    final pending = Completer<Map<String, Object?>>();
    final api = _FakeApi((path, body) {
      if (body != null) return pending.future;
      return {
        'document': {'code': 'HD-01', 'type': 'HD', 'customer_id': 'c1'},
        'lines': [
          {
            'id': 'l1',
            'name': 'Áo',
            'quantity': 2,
            'remaining': 2,
            'unit_price': 100000,
          },
        ],
      };
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReturnFlowDialog(client: OpsClient(api), documentId: 'hd1'),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.add_circle_outline));
    await t.pump(const Duration(milliseconds: 450));
    expect(api.calls.last.$2?['quote'], true);
    await t.tap(find.byIcon(Icons.remove_circle_outline));
    pending.complete({
      'quote': {
        'refund': 100000,
        'cash_due': -100000,
        'returned_value': 100000,
      },
    });
    await t.pump(const Duration(milliseconds: 50));
    await t.pump();
    expect(find.text('Hoàn tiền cho khách'), findsNothing);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Lưu phiếu'))
          .onPressed,
      isNull,
    );
    await t.pump(const Duration(milliseconds: 450));
    expect(api.calls, hasLength(2));
  });

  testWidgets('Đổi hàng 390 px giữ ô tiền, xác nhận nợ, thử lại đúng phiếu', (
    t,
  ) async {
    await _wide(t);
    t.view.physicalSize = const Size(390, 844);
    final sent = <Map<String, Object?>>[];
    final api = _FakeApi((path, body) {
      if (body == null) {
        return {
          'document': {
            'code': 'HD-01',
            'type': 'HD',
            'customer_id': 'c1',
            'customer_name': 'An',
          },
          'lines': [
            {
              'id': 'l1',
              'name': 'Áo sơ mi',
              'size': 'M',
              'color': 'Trắng',
              'quantity': 2,
              'remaining': 2,
              'unit_price': 100000,
            },
          ],
        };
      }
      if (body['quote'] == true) {
        return {
          'quote': {
            'cash_due': 50000,
            'received': 0,
            'refund': 0,
            'debt_offset': 0,
            'new_debt': 50000,
            'returned_value': 100000,
            'replacement_value': 150000,
            'total': 50000,
          },
        };
      }
      sent.add(body);
      if (sent.length == 1) throw TimeoutException('QA');
      return {'document_id': body['id'], 'code': 'DT-01'};
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) =>
                    ReturnFlowDialog(client: OpsClient(api), documentId: 'hd1'),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Mở'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.add_circle_outline));
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Lưu phiếu');
    final field = find.widgetWithText(TextField, 'Khách trả thêm');
    await t.enterText(
      find.widgetWithText(TextField, 'Lý do đổi/trả (bắt buộc)'),
      'Đổi áo',
    );
    await t.ensureVisible(field);
    await t.enterText(field, '50001');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(field, '20000');
    await t.pumpAndSettle();
    expect(field, findsOneWidget);
    expect(api.calls, hasLength(2));
    await t.tap(save);
    await t.pumpAndSettle();
    expect(
      find.textContaining('Thu thêm 20.000 đ. Ghi nợ An 30.000 đ.'),
      findsOneWidget,
    );
    await t.tap(save.last);
    await t.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(sent.single['expected_settlement'], containsPair('new_debt', 30000));
    await t.tap(find.text('Thử lại cùng phiếu'));
    await t.pumpAndSettle();
    expect(sent, hasLength(2));
    expect(sent.first, equals(sent.last));
    expect(find.text('Mở'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Đổi trả Web: chọn món, xem chênh lệch rồi xác nhận lưu phiếu', (
    tester,
  ) async {
    await _wide(tester);
    final api = _FakeApi((path, body) {
      if (path.startsWith('/web/returns?id=')) {
        return {
          'document': {
            'id': 'hd1',
            'code': 'HD-001',
            'type': 'HD',
            'customer_id': 'c1',
            'cancelled': 0,
          },
          'lines': [
            {
              'id': 'l1',
              'name': 'Áo sơ mi',
              'size': 'M',
              'color': 'Trắng',
              'quantity': 3,
              'returned': 0,
              'remaining': 3,
              'unit_price': 100000,
            },
          ],
        };
      }
      if (path == '/web/returns') {
        if (body!['quote'] == true) {
          return {
            'quote': {
              'returned_value': 100000,
              'replacement_value': 0,
              'debt_offset': 0,
              'cash_due': 0,
              'refund': 100000,
              'received': 0,
              'new_debt': 0,
              'total': 100000,
            },
          };
        }
        return {
          'document_id': body['id'],
          'code': 'DT-001',
          'settlement': {'refund': 100000},
        };
      }
      throw StateError('Không mong đợi $path');
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) =>
                    ReturnFlowDialog(client: OpsClient(api), documentId: 'hd1'),
              ),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_circle_outline).first);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Hoàn tiền cho khách'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Lý do đổi/trả (bắt buộc)'),
      'Khách đổi ý',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu phiếu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu phiếu').last);
    await tester.pumpAndSettle();
    final saved = api.calls
        .lastWhere((c) => c.$2?['quote'] != true && c.$2 != null)
        .$2!;
    expect(saved['items'], [
      {'line_id': 'l1', 'quantity': 1},
    ]);
    expect(saved['reason'], 'Khách đổi ý');
    expect(saved['void_original'], false);
    expect(saved['expected_cash_due'], 0);
  });
}
