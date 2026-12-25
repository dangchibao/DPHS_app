import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/core/ui/widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_slips.dart';
import 'package:ngoc_thanh_pos/features/web/web_transfers_page.dart';

typedef _Data = Map<String, Object?>;

const _items =
    '[{"variant_id":"v1","name":"Áo sơ mi","size":"M","color":"Trắng","quantity":4},'
    '{"variant_id":"v2","name":"Áo sơ mi","size":"L","color":"Trắng","quantity":1}]';

_Data _sent(int number, _Data extra) => {
  'id': 'ck$number',
  'code': 'CK-CN01-WEB-20261225-00$number',
  'issued_at': '2026-12-25T07:05:00.000Z',
  'metadata_json': jsonEncode({
    'target_store_code': 'NT-CN02',
    'target_device_code': 'WEBCN02',
    'notes': 'Điều hàng',
  }),
  'items_json': _items,
  'dispatched': 1,
  'cancelled': 0,
  'can_cancel': 0,
  ...extra,
};

/// Máy chủ giả có một phiếu của từng trạng thái và một phiếu chờ quầy này nhận.
class _Shop extends CloudApi {
  _Shop() : super('https://fixture.test');
  final posts = <_Data>[];
  int reads = 0;

  /// Lỗi trả về cho từng lần gửi, `null` là gửi được.
  final failures = <Object?>[];
  late List<_Data> outgoing = [
    _sent(1, {'can_cancel': 1}),
    _sent(2, {'dispatched': 0, 'can_cancel': 1}),
    _sent(3, {}),
    _sent(4, {
      'received_counts':
          '[{"variant_id":"v1","quantity":3},{"variant_id":"v2","quantity":1}]',
      'receiver_name': 'Lan',
      'receipt_reason': 'Rách bao',
    }),
    _cancel(_sent(5, {}), 'Nhầm size'),
  ];
  List<_Data> incoming = [
    {
      'id': 'offer',
      'source_code': 'CK-CN02-WEBCN02-20261225-009',
      'source_store_code': 'NT-CN02',
      'source_device_code': 'WEBCN02',
      'dispatched_at': '2026-12-25T07:05:00.000Z',
      'items_json': _items,
      'notes': 'Bổ sung',
    },
  ];

  static _Data _cancel(_Data row, Object? reason) => {
    ...row,
    'cancelled': 1,
    'can_cancel': 0,
    'received_counts':
        '[{"variant_id":"v1","quantity":0},{"variant_id":"v2","quantity":0}]',
    'receiver_name': 'Chủ QA',
    'receipt_reason': reason,
    'received_at': '2026-12-25T07:30:00.000Z',
  };

  @override
  Future<_Data> send(
    String path, {
    _Data? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    if (body == null) {
      reads++;
      return {
        'targets': [
          {'device_id': 'd2'},
        ],
        'outgoing': outgoing,
        'incoming': incoming,
      };
    }
    posts.add(body);
    final failure = failures.isEmpty ? null : failures.removeAt(0);
    if (failure != null) throw failure;
    outgoing = [
      for (final row in outgoing)
        row['id'] == body['document_id'] ? _cancel(row, body['reason']) : row,
    ];
    return {
      'id': body['id'],
      'document_id': body['document_id'],
      'code': 'CK',
      'cancelled': true,
    };
  }
}

Future<_Shop> _show(WidgetTester t, {double width = 1280}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final api = _Shop();
  addTearDown(api.close);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: WebTransfersPage(api: api)),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester t, Finder item) async {
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(OpsDialog), matching: find.text(text));

/// Dòng của phiếu số [number] trong danh sách đã gửi.
Finder _row(int number, Finder item) => find.descendant(
  of: find.ancestor(
    of: find.textContaining('Chuyển kho #00$number · tới'),
    matching: find.byType(OperationRow),
  ),
  matching: item,
);

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'Chỉ phiếu của quầy chưa ai nhận mới có nút hủy, đọc được ở ${width.toInt()} px',
      (t) async {
        final shop = await _show(t, width: width);
        for (final (number, state) in [
          (1, 'Chờ nhận'),
          (2, 'Chưa gửi'),
          (3, 'Chờ nhận'),
          (4, 'Nhận thiếu'),
          (5, 'Đã hủy'),
        ]) {
          expect(
            t.widget<StatusPill>(_row(number, find.byType(StatusPill))).text,
            state,
          );
          expect(
            _row(number, find.text('Hủy phiếu')),
            number <= 2 ? findsOneWidget : findsNothing,
          );
        }
        expect(
          _row(2, find.textContaining('lúc gửi bị gián đoạn')),
          findsOneWidget,
        );
        expect(_row(3, find.textContaining('gián đoạn')), findsNothing);
        expect(
          _row(4, find.textContaining('M/Trắng · Nhận 3/4 (thiếu 1)')),
          findsOneWidget,
        );
        // Phiếu hủy vẫn ghi số đã gửi, không hiện như bên kia nhận 0.
        expect(_row(5, find.textContaining('M/Trắng\u00a0×4')), findsOneWidget);
        expect(
          _row(
            5,
            find.textContaining('Đã hủy 25/12/2026 14:30 · Chủ QA: Nhầm size'),
          ),
          findsOneWidget,
        );
        for (final number in [1, 2]) {
          final box = t.getRect(_row(number, find.byType(OutlinedButton)));
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(width));
        }
        expect(shop.posts, isEmpty);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Hủy phiếu bắt buộc lý do, mất mạng gửi lại cùng nội dung rồi tải lại danh sách',
    (t) async {
      final shop = await _show(t, width: 390);
      shop.failures.add(TimeoutException('QA'));
      await _tap(t, _row(1, find.text('Hủy phiếu')));
      expect(_inDialog('NT-CN02 / WEBCN02'), findsOneWidget);
      expect(_inDialog('Áo sơ mi · M/Trắng'), findsOneWidget);
      expect(_inDialog('cộng lại 4'), findsOneWidget);
      await _tap(t, _inDialog('Hủy phiếu'));
      expect(find.text('Nhập lý do hủy phiếu.'), findsOneWidget);
      expect(shop.posts, isEmpty);

      await t.enterText(find.byType(TextField), ' Gửi nhầm cửa hàng ');
      await _tap(t, _inDialog('Hủy phiếu'));
      expect(find.textContaining('Chưa xác nhận được'), findsOneWidget);
      expect(shop.reads, 1);
      await _tap(t, find.text('Thử hủy lại'));
      expect(find.byType(OpsDialog), findsNothing);
      expect(find.textContaining('Hàng đã cộng lại vào quầy'), findsOneWidget);
      expect(shop.posts, hasLength(2));
      expect(shop.posts.last, shop.posts.first);
      expect(shop.posts.first, {
        'action': 'cancel',
        'id': isA<String>(),
        'document_id': 'ck1',
        'reason': 'Gửi nhầm cửa hàng',
      });
      expect(shop.reads, 2);
      expect(
        t.widget<StatusPill>(_row(1, find.byType(StatusPill))).text,
        'Đã hủy',
      );
      expect(_row(1, find.text('Hủy phiếu')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Bên kia vừa nhận, hoặc bên gửi vừa hủy: khóa nút và tải lại khi đóng',
    (t) async {
      final shop = await _show(t);
      shop.failures.add(
        const CloudError(
          409,
          'DOCUMENT_CHANGED',
          'Cửa hàng nhận đã xác nhận phiếu này nên không hủy được nữa.',
        ),
      );
      await _tap(t, _row(1, find.text('Hủy phiếu')));
      await t.enterText(find.byType(TextField), 'Gửi nhầm');
      await _tap(t, _inDialog('Hủy phiếu'));
      expect(find.textContaining('đã xác nhận phiếu này'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Hủy phiếu'),
            )
            .onPressed,
        isNull,
      );
      await _tap(t, find.text('Quay lại'));
      expect(shop.reads, 2);

      shop.failures.add(
        const CloudError(409, 'DOCUMENT_CHANGED', 'Bên gửi đã hủy phiếu này.'),
      );
      await _tap(t, find.text('Nhận hàng'));
      shop.incoming = [];
      await _tap(t, find.text('Xác nhận số thực nhận'));
      expect(find.text('Bên gửi đã hủy phiếu này.'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Xác nhận số thực nhận'),
            )
            .onPressed,
        isNull,
      );
      await _tap(t, find.text('Đóng'));
      expect(shop.reads, 3);
      expect(find.text('Không có hàng nào đang chờ nhận'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  test('Chỉ coi là đã hủy khi máy chủ trả đúng yêu cầu và đúng phiếu', () {
    const body = {'id': 'r', 'document_id': 'ck1', 'reason': 'Nhầm'};
    const good = {'id': 'r', 'document_id': 'ck1', 'cancelled': true};
    bool confirmed(_Data result) =>
        WebOperation.cancelTransfer.confirmed(body, result);
    expect(confirmed(good), isTrue);
    expect(confirmed({...good, 'id': 'khac'}), isFalse);
    expect(confirmed({...good, 'document_id': 'ck2'}), isFalse);
    expect(confirmed({...good, 'cancelled': false}), isFalse);
  });

  testWidgets('Phiếu in ghi rõ đã hủy, ai hủy và vì sao', (t) async {
    Slip slip([String cancelled = '']) => transferSlip(
      code: 'CK-CN01-WEB-20261225-003',
      at: '2026-12-25T03:00:00Z',
      from: 'CN01 · Quầy Web',
      to: 'NT-CN02 · Quầy WEBCN02',
      items: slipItems(_items),
      cancelled: cancelled,
    );
    expect(slip().cancelled, isFalse);
    final cancelled = slip('Đã hủy 25/12/2026 14:30 · Chủ QA: Nhầm size');
    expect(cancelled.cancelled, isTrue);
    expect(cancelled.info.last, contains('Chủ QA: Nhầm size'));
    final bytes = (await t.runAsync(
      () => buildSlip(cancelled, const SlipStore()),
    ))!;
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
