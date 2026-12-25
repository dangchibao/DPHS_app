import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/document_ref.dart';
import 'package:ngoc_thanh_pos/features/web/web_invoice_pdf.dart';
import 'package:ngoc_thanh_pos/features/web/web_invoices_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_returns_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_tailoring_page.dart';

typedef _Data = Map<String, Object?>;

const _order = 'MR-CN01-WEB-20261220-004';
const _slip = 'DT-CN01-WEB-20261225-002';

/// Máy chủ giả giữ một đơn may 350.000 đ, có thể hủy, mất mạng hoặc báo cũ.
class _Shop extends CloudApi {
  _Shop({this.paid = 200000, this.step = 1}) : super('https://fixture.test');
  int paid, step;
  _Data? cancelled;
  final posts = <_Data>[], reads = <Uri>[];

  /// Lỗi trả về cho từng lần gửi, `null` là gửi được.
  final failures = <Object?>[];

  /// Đơn được hủy ở máy chủ nhưng phản hồi không về tới trình duyệt.
  bool loseReply = false;

  /// Mã đơn vừa nhận trong lần thử này và lỗi khi mở lại chi tiết của nó.
  String? created;
  Object? detailFailure;

  /// Đọc phiếu để in, mặc định là mất mạng.
  _Data Function(Uri uri) invoice = (_) => throw TimeoutException('QA');

  @override
  Future<_Data> send(
    String path, {
    _Data? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    final uri = Uri.parse(path);
    if (body == null) reads.add(uri);
    if (body != null) {
      posts.add(body);
      final failure = failures.isEmpty ? null : failures.removeAt(0);
      if (failure != null && !loseReply) throw failure;
      if (body['action'] == null) {
        created = body['id'] as String;
        final total = body['expected_total']! as int;
        final got = body['received']! as int;
        paid = got > total ? total : got;
        return {
          'id': created,
          'document_id': created,
          'code': _order,
          'total': total,
          'paid': paid,
          'change': got - paid,
          'debt': total - paid,
        };
      }
      final refund = body['refund']! as int;
      cancelled ??= {
        'document_id': body['id'],
        'code': _slip,
        'reason': body['reason'],
        'created_at': '2026-12-25T03:00:00.000Z',
        'user_name': 'Chủ',
        'refund': refund,
        'kept': paid - refund,
        'debt_cleared': 350000 - paid,
        'method': refund > 0 ? body['method'] : null,
      };
      if (failure != null) throw failure;
      return {
        'id': body['id'],
        'document_id': body['document_id'],
        'code': _slip,
        'cancelled': true,
        'refund': refund,
        'kept': paid - refund,
        'debt_cleared': 350000 - paid,
      };
    }
    final id = uri.queryParameters['id'];
    if (uri.path == '/web/tailoring' &&
        id != null &&
        (id == 'mr' || id == created)) {
      if (detailFailure case final failure?) {
        detailFailure = null;
        throw failure;
      }
      return {
        'order': {
          'id': id,
          'code': _order,
          'total': 350000,
          'debt': cancelled == null ? 350000 - paid : 0,
          'customer_id': 'c1',
          'customer_name': 'Chị Hà',
          'phone': '0977000111',
          'issued_at': '2026-12-20T03:00:00.000Z',
          'tailoring': {
            'measurements': {'chest': 855, 'waist': 700, 'weight': 40500},
            'option_labels': <Object?>[],
            'due_date': '2026-12-22',
            'rule_name': 'Phụ thu chuẩn',
            'per_unit_fee': 5000,
          },
        },
        'lines': <Object?>[],
        'payments': <Object?>[],
        'events': [
          for (final type in [
            'TAILOR_SEWING',
            'TAILOR_READY',
            'TAILOR_DELIVERED',
          ].take(step))
            {
              'type': type,
              'reason': type,
              'created_at': '2026-12-21T03:00:00.000Z',
            },
          if (cancelled != null)
            {
              'type': 'CANCELLED',
              'reason': cancelled!['reason'],
              'created_at': '2026-12-25T03:00:00.000Z',
            },
        ],
        'cancellation': cancelled,
      };
    }
    if (uri.queryParameters['rules'] == '1') {
      return {
        'rows': [
          {
            'id': 'rule',
            'name': 'Phụ thu chuẩn',
            'config': {
              'base_fee': 0,
              'rates': <String, Object?>{},
              'options': <String, Object?>{},
            },
          },
        ],
      };
    }
    if (uri.path == '/web/sell/products') {
      return {
        'rows': [
          {
            'id': 'v',
            'name': 'Mẫu áo',
            'size': 'M',
            'color': 'Trắng',
            'sku': 'QA-M',
            'price': 350000,
            'device_quantity': 10,
          },
        ],
      };
    }
    if (uri.path == '/web/tailoring') {
      return {
        'rows': [
          {
            'id': 'mr',
            'code': _order,
            'customer_name': 'Chị Hà',
            'due_date': '2026-12-22',
            'total': 350000,
            'debt': cancelled == null ? 350000 - paid : 0,
            'status': step,
            'cancelled': cancelled == null ? 0 : 1,
          },
        ],
        'has_more': false,
      };
    }
    if (uri.path == '/web/invoices') return invoice(uri);
    throw StateError('Không ngờ tới $path');
  }
}

Future<void> _show(WidgetTester t, Widget child, {double width = 1150}) async {
  t.view.physicalSize = Size(width, 920);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await t.pumpAndSettle();
}

Future<void> _open(
  WidgetTester t,
  _Shop shop, {
  double width = 1150,
  bool canCancel = true,
}) async {
  addTearDown(shop.close);
  await _show(
    t,
    WebTailoringPage(
      api: shop,
      canSell: true,
      canCollect: true,
      canCancel: canCancel,
    ),
    width: width,
  );
  await _tap(t, 'Đơn may #004 · Chị Hà');
}

Future<void> _tap(WidgetTester t, String text) async {
  final item = find.text(text).last;
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

final _amount = find.widgetWithText(TextField, 'Số tiền trả lại khách');
final _reason = find.widgetWithText(TextField, 'Lý do hủy');

void main() {
  testWidgets('Hủy đơn may: nhập số tiền trả, thấy ngay phần giữ lại', (
    t,
  ) async {
    final shop = _Shop();
    await _open(t, shop, width: 390);
    await _tap(t, 'Hủy đơn');
    expect(find.text('Hủy đơn may #004'), findsOneWidget);
    expect(find.text('Nợ sẽ xóa'), findsOneWidget);
    expect(find.text('Cửa hàng giữ lại'), findsNothing);

    // Bắt buộc nhập rõ số tiền và lý do, kể cả khi không trả đồng nào.
    await _tap(t, 'Hủy đơn');
    expect(find.textContaining('Nhập 0 nếu không trả'), findsOneWidget);
    await _tap(t, 'Không trả');
    expect(find.text('Hủy, không trả tiền'), findsOneWidget);
    expect(find.text('Trả lại bằng'), findsNothing);
    await _tap(t, 'Trả hết 200.000 đ');
    expect(find.text('Hủy và trả 200.000 đ'), findsOneWidget);
    expect(find.text('0 đ'), findsOneWidget);

    await t.enterText(_amount, '200001');
    await t.pumpAndSettle();
    expect(find.textContaining('Khách mới trả 200.000 đ'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Hủy đơn'))
          .onPressed,
      isNull,
    );

    await t.enterText(_amount, '80000');
    await t.pumpAndSettle();
    expect(find.text('120.000 đ'), findsOneWidget);
    await _tap(t, 'Hủy và trả 80.000 đ');
    expect(find.text('Nhập lý do hủy đơn.'), findsOneWidget);
    expect(shop.posts, isEmpty);

    await t.enterText(_reason, ' Khách đổi ý ');
    await _tap(t, 'Tiền mặt');
    await _tap(t, 'Chuyển khoản');
    await _tap(t, 'Hủy và trả 80.000 đ');
    expect(shop.posts.single, {
      'action': 'cancel',
      'id': isNotEmpty,
      'document_id': 'mr',
      'refund': 80000,
      'method': 'bank',
      'reason': 'Khách đổi ý',
      'expected_paid': 200000,
    });
    expect(
      find.text(
        'Đã hủy đơn may #004. Trả lại khách 80.000 đ. Cửa hàng giữ 120.000 đ.',
      ),
      findsOneWidget,
    );

    // Chi tiết tải lại: không còn thu tiền, chuyển bước hay hủy lần nữa.
    expect(find.textContaining('đã hủy khi đang ở bước Đang may'), findsOne);
    expect(find.text('80.000 đ · chuyển khoản'), findsOneWidget);
    expect(find.text('Khách đổi ý'), findsOneWidget);
    expect(find.text('In phiếu hủy'), findsOneWidget);
    for (final gone in ['Hủy đơn', 'Thu tiền', 'Chuyển sang: May xong']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(t.takeException(), isNull);

    await _tap(t, 'Đóng');
    expect(find.text('Đã hủy'), findsNWidgets(2));
    expect(find.text('Quá hẹn'), findsOneWidget, reason: 'chỉ còn nút lọc');
  });

  testWidgets('Khách chưa trả tiền thì không hỏi số tiền trả lại', (t) async {
    final shop = _Shop(paid: 0, step: 0);
    await _open(t, shop);
    await _tap(t, 'Hủy đơn');
    expect(_amount, findsNothing);
    await t.enterText(_reason, 'Nhập nhầm');
    await _tap(t, 'Hủy đơn');
    expect(shop.posts.single['refund'], 0);
    expect(shop.posts.single['expected_paid'], 0);
    expect(
      find.text('Đã hủy đơn may #004. Không trả lại tiền.'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Mất phản hồi: báo khoan trả tiền và gửi lại đúng phiếu cũ', (
    t,
  ) async {
    final shop = _Shop()
      ..loseReply = true
      ..failures.add(TimeoutException('QA'));
    await _open(t, shop);
    await _tap(t, 'Hủy đơn');
    await _tap(t, 'Trả hết 200.000 đ');
    await t.enterText(_reason, 'Khách đổi ý');
    await _tap(t, 'Hủy và trả 200.000 đ');
    expect(find.textContaining('Khoan trả tiền cho khách'), findsOneWidget);
    expect(find.text('Quay lại'), findsNothing);
    await _tap(t, 'Thử hủy lại');
    expect(shop.posts, hasLength(2));
    expect(shop.posts.last, shop.posts.first);
    expect(find.textContaining('Trả lại khách 200.000 đ.'), findsOneWidget);
  });

  testWidgets('Quầy khác vừa đổi đơn: không gửi tiếp, quay lại thì tải mới', (
    t,
  ) async {
    final shop = _Shop();
    shop.failures.add(
      CloudError(409, 'STALE_EDIT', 'Số tiền khách đã trả vừa thay đổi.'),
    );
    await _open(t, shop);
    await _tap(t, 'Hủy đơn');
    await _tap(t, 'Không trả');
    await t.enterText(_reason, 'Khách đổi ý');
    await _tap(t, 'Hủy, không trả tiền');
    expect(find.textContaining('vừa thay đổi'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Hủy, không trả tiền'),
          )
          .onPressed,
      isNull,
    );
    shop.paid = 350000;
    await _tap(t, 'Quay lại');
    expect(find.text('Thu tiền'), findsNothing);
    await _tap(t, 'Hủy đơn');
    expect(find.text('Trả hết 350.000 đ'), findsOneWidget);
  });

  testWidgets('Nhận đơn xong mở sẵn đơn, mất mạng vẫn thấy đơn đã lưu', (
    t,
  ) async {
    final shop = _Shop(step: 0);
    addTearDown(shop.close);
    await _show(
      t,
      WebTailoringPage(
        api: shop,
        canSell: true,
        canCollect: true,
        canCancel: true,
      ),
    );
    await _tap(t, 'Nhận đơn may');
    await t.tap(find.byKey(const ValueKey('size-v')));
    await t.pumpAndSettle();
    for (final field in [
      'Ngực (cm)',
      'Eo (cm)',
      'Mông (cm)',
      'Dài áo (cm)',
      'Dài quần (cm)',
      'Vai (cm)',
      'Chiều cao (cm)',
      'Cân nặng (kg)',
    ]) {
      final input = find.widgetWithText(TextField, field);
      await t.ensureVisible(input);
      await t.enterText(input, '80');
    }
    final name = find.widgetWithText(TextField, 'Tên khách hàng (bắt buộc)');
    await t.ensureVisible(name);
    await t.enterText(name, 'Chị Hà');
    final deposit = find.widgetWithText(TextField, 'Tiền cọc / đã thu');
    await t.ensureVisible(deposit);
    await t.enterText(deposit, '200000');
    await t.pumpAndSettle();
    shop.detailFailure = TimeoutException('QA');
    await _tap(t, 'Xác nhận đơn may');
    final note = find.textContaining(
      'Đã nhận đơn may #004. Đã thu 200.000 đ. Còn thu 150.000 đ.',
    );
    expect(shop.posts, hasLength(1));
    expect(note, findsOneWidget);
    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
    await _tap(t, 'Thử lại');
    expect(note, findsOneWidget);
    expect(find.text('In phiếu may'), findsOneWidget);
    // Sau khi hủy, lời báo cũ còn ghi "Còn thu" nên phải mất đi.
    await _tap(t, 'Hủy đơn');
    await _tap(t, 'Không trả');
    await t.enterText(_reason, 'Khách đổi ý');
    await _tap(t, 'Hủy, không trả tiền');
    expect(find.textContaining('Đơn may này đã hủy'), findsOneWidget);
    expect(note, findsNothing);
    expect(shop.posts, hasLength(2));
  });

  testWidgets('Trên điện thoại các nút của đơn cách nhau, không dính', (
    t,
  ) async {
    await _open(t, _Shop(), width: 390);
    final buttons = [
      for (final label in [
        'In phiếu may',
        'Thu tiền',
        'Hủy đơn',
        'Chuyển sang: May xong',
        'Đóng',
      ])
        t.getRect(
          find.ancestor(
            of: find.text(label),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        ),
    ];
    for (var i = 0; i < buttons.length; i++) {
      expect(buttons[i].left, greaterThan(12));
      expect(buttons[i].right, lessThan(378));
      for (final other in buttons.skip(i + 1)) {
        expect(buttons[i].inflate(7).overlaps(other), isFalse);
      }
    }
    // Trước đây mỗi nút một hàng, chiếm gần một phần ba màn hình.
    expect({
      for (final b in buttons) b.center.dy.round(),
    }, hasLength(lessThan(buttons.length)));
    expect(t.takeException(), isNull);
  });

  testWidgets('In phiếu may và phiếu hủy đọc đúng chứng từ', (t) async {
    final shop = _Shop();
    await _open(t, shop);
    expect(find.text('Ngực: 85,5 cm'), findsOneWidget);
    expect(find.text('Eo: 70 cm'), findsOneWidget);
    expect(find.text('Cân nặng: 40,5 kg'), findsOneWidget);
    await _tap(t, 'In phiếu may');
    expect('${shop.reads.last}', '/web/invoices?id=mr');
    // Mất mạng lúc in: báo lỗi trong đơn, không đóng đơn.
    expect(find.textContaining('Không kết nối được máy chủ'), findsOneWidget);
    await _tap(t, 'Hủy đơn');
    await _tap(t, 'Không trả');
    await t.enterText(_reason, 'Khách đổi ý');
    await _tap(t, 'Hủy, không trả tiền');
    expect(find.text('In phiếu may'), findsNothing);
    await _tap(t, 'In phiếu hủy');
    expect('${shop.reads.last}', '/web/invoices?id=${shop.posts.single['id']}');
    expect(t.takeException(), isNull);
  });

  testWidgets('Nút hủy chỉ có khi đủ quyền và đơn chưa giao', (t) async {
    await _open(t, _Shop(), canCancel: false);
    expect(find.text('Chuyển sang: May xong'), findsOneWidget);
    expect(find.text('Hủy đơn'), findsNothing);
    await _tap(t, 'Đóng');
    await t.pumpWidget(const SizedBox());
    await _open(t, _Shop(step: 3));
    expect(find.text('Hủy đơn'), findsNothing);
  });

  testWidgets('Lọc đơn đã hủy gửi đúng bộ lọc lên máy chủ', (t) async {
    final shop = _Shop()..cancelled = {'refund': 0};
    addTearDown(shop.close);
    await _show(
      t,
      WebTailoringPage(
        api: shop,
        canSell: true,
        canCollect: true,
        canCancel: true,
      ),
    );
    await _tap(t, 'Đang may');
    expect(shop.reads.last.queryParameters['status'], '1');
    expect(find.textContaining('Chị Hà'), findsNothing);
    await t.tap(find.widgetWithText(FilterChip, 'Đã hủy'));
    await t.pumpAndSettle();
    expect(shop.reads.last.queryParameters['status'], 'cancelled');
    expect(find.textContaining('Chị Hà'), findsOneWidget);
    await t.tap(find.widgetWithText(FilterChip, 'Đã hủy'));
    await t.pumpAndSettle();
    expect(shop.reads.last.queryParameters, isNot(contains('status')));
  });

  testWidgets('Hóa đơn và lịch sử đổi trả ghi rõ phiếu hủy đơn may', (t) async {
    final metadata = jsonEncode({
      'original_code': _order,
      'reason': 'Khách đổi ý',
      'void_original': true,
      'returned_value': 230000,
      'replacement_value': 0,
      'debt_offset': 150000,
      'refund': 80000,
      'cash_due': -80000,
      'deposit_kept': 120000,
    });
    final slip = <String, Object?>{
      'document': {
        'id': 'dt',
        'code': _slip,
        'type': 'DT',
        'kind': 'return',
        'issued_at': '2026-12-25T03:00:00.000Z',
        'total': 80000,
        'customer_name': 'Chị Hà',
        'user_name': 'Chủ',
        'metadata_json': metadata,
      },
      'lines': <Object?>[],
      'returned_lines': [
        {
          'name': 'Áo sơ mi',
          'size': 'May riêng',
          'color': 'Trắng',
          'quantity': 2,
          'credit': 230000,
        },
      ],
      'payments': [
        {
          'direction': 'refund',
          'method': 'cash',
          'amount': 80000,
          'created_at': '2026-12-25T03:00:00.000Z',
        },
      ],
      'events': <Object?>[],
      'outstanding': 0,
    };
    final api = _Reply(
      (uri) => uri.queryParameters['id'] == 'dt'
          ? slip
          : {
              'rows': [
                {
                  'id': 'dt',
                  'code': _slip,
                  'original_code': _order,
                  'type': 'DT',
                  'kind': 'return',
                  'original_type': 'MR',
                  'void_original': 1,
                  'issued_at': '2026-12-25T03:00:00.000Z',
                  'total': 0,
                  'refund': 0,
                  'outstanding': 0,
                  'customer_name': 'Chị Hà',
                  'reason': 'Khách đổi ý',
                },
              ],
              'has_more': false,
            },
    );
    addTearDown(api.close);
    await _show(
      t,
      WebInvoicesPage(
        api: api,
        canCollect: true,
        canReturn: true,
        canVoid: true,
      ),
      width: 390,
    );
    expect(find.textContaining('Hủy đơn may'), findsOneWidget);
    expect(find.text('Không hoàn tiền'), findsOneWidget);
    await _tap(t, 'Phiếu đổi trả #002 · Chị Hà');
    // Không ghi "hàng khách trả": đồ may chưa từng rời kho.
    expect(find.text('Đồ may đã hủy'), findsOneWidget);
    expect(find.text('Hàng khách trả'), findsNothing);
    for (final (label, value) in [
      ('Giá trị đơn may', '350.000 đ'),
      ('Khách đã trả', '200.000 đ'),
      ('Nợ đã xóa', '150.000 đ'),
      ('Cửa hàng giữ lại', '120.000 đ'),
    ]) {
      expect(find.text(label), findsOneWidget);
      expect(find.text(value), findsOneWidget);
    }
    expect(find.text('Hoàn khách'), findsOneWidget);
    expect(find.text('Đổi/trả'), findsNothing);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    await _show(t, WebReturnsPage(api: api, canVoid: true));
    await _tap(t, 'Lịch sử');
    expect(find.text('Hủy đơn may'), findsOneWidget);

    final pdf = await t.runAsync(() => buildWebInvoicePdf(slip));
    expect(String.fromCharCodes(pdf!.take(5)), '%PDF-');
  });

  test('Nhãn loại phiếu và số tiền trên phiếu hủy đơn may', () {
    String label(int voided, String? original, [String kind = 'return']) =>
        returnKindLabel({
          'void_original': voided,
          'original_type': original,
          'kind': kind,
        });
    expect(label(1, 'MR'), 'Hủy đơn may');
    expect(label(1, 'HD'), 'Hủy hóa đơn');
    // Máy chủ bản trước chưa gửi loại chứng từ gốc.
    expect(returnKindLabel({'void_original': 1}), 'Hủy hóa đơn');
    expect(label(0, 'HD', 'exchange'), 'Đổi hàng');
    expect(label(0, 'HD'), 'Trả hàng');
    expect(tailorCancelAmounts({'refund': 5000, 'debt_offset': 0}), isNull);
    expect(
      tailorCancelAmounts({'refund': 0, 'debt_offset': 0, 'deposit_kept': 9}),
      [('Giá trị đơn may', 9), ('Khách đã trả', 9), ('Cửa hàng giữ lại', 9)],
    );
    expect(settlementLabel({'refund': 0, 'deposit_kept': 9}), 'Hoàn khách');
  });
}

class _Reply extends CloudApi {
  _Reply(this.reply) : super('https://fixture.test');
  final _Data Function(Uri uri) reply;
  @override
  Future<_Data> send(
    String path, {
    _Data? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async => reply(Uri.parse(path));
}
