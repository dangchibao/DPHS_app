import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/core/ui/widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_catalog_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_customers_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_debts_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_pos_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_price_dialog.dart';
import 'package:ngoc_thanh_pos/features/web/web_schools_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_slips.dart';
import 'package:ngoc_thanh_pos/features/web/web_store_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_student_import.dart';

typedef _Body = Map<String, Object?>;

/// Lưu lại tệp để xem bằng mắt khi chạy với `--dart-define=WRITE_REPORT_QA=true`.
Future<void> _keep(String name, List<int> bytes) async {
  if (!const bool.fromEnvironment('WRITE_REPORT_QA')) return;
  const root = String.fromEnvironment(
    'REPORT_QA_DIR',
    defaultValue: '../artifacts',
  );
  final dir = await Directory('$root/output/pdf').create(recursive: true);
  await File('${dir.path}/$name.pdf').writeAsBytes(bytes);
}

class _Api extends CloudApi {
  _Api(this.handler) : super('https://fixture.test');
  final FutureOr<_Body> Function(Uri uri, _Body? body) handler;
  final posts = <_Body>[];
  final gets = <Uri>[];
  @override
  Future<_Body> send(
    String path, {
    _Body? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    final uri = Uri.parse(path);
    body == null ? gets.add(uri) : posts.add(body);
    return handler(uri, body);
  }
}

Future<void> _show(WidgetTester t, Widget child, {double width = 1280}) async {
  t.view.physicalSize = Size(width, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await t.pumpAndSettle();
}

Future<void> _press(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextField, label);

/// Mở một hộp thoại từ một nút, như trên các trang.
Widget _opener(void Function(BuildContext context) open) => Builder(
  builder: (context) =>
      TextButton(onPressed: () => open(context), child: const Text('Mở')),
);

void main() {
  group('Đọc danh sách lớp dán từ Excel', () {
    List<List<String>> read(String text) => [
      for (final r in parseStudents(text).rows)
        [r.code, r.name, r.parent, r.phone],
    ];

    test('Có tiêu đề thì cột đứng thứ tự nào cũng được', () {
      expect(
        read(
          'STT\tHọ và tên đệm\tTên\tNgày sinh\tSố điện thoại\tPhụ huynh\tMã HS\n'
          '1\tNguyễn Văn\tAn\t01/02/2018\t912345678\tNguyễn Bình\tHS01\n'
          '2\tTrần Thị\tBé\t\t0988 111.222\t\t\n',
        ),
        [
          ['HS01', 'Nguyễn Văn An', 'Nguyễn Bình', '0912345678'],
          ['', 'Trần Thị Bé', '', '0988111222'],
        ],
      );
      expect(read('Tên;Điện thoại\nLê  Cúc;+84 912 000 111'), [
        ['', 'Lê Cúc', '', '0912000111'],
      ]);
    });

    test('Không tiêu đề thì nhận cột số thứ tự và điện thoại', () {
      expect(
        read('1\tA01\tAn\tBình\t0912345678\r\n2\tA02\tBé\tCường\t0912345679'),
        [
          ['A01', 'An', 'Bình', '0912345678'],
          ['A02', 'Bé', 'Cường', '0912345679'],
        ],
      );
      expect(read('Nguyễn An\nTrần Bé'), [
        ['', 'Nguyễn An', '', ''],
        ['', 'Trần Bé', '', ''],
      ]);
      expect(read('Nguyễn An\tNguyễn Bình\t0912345678'), [
        ['', 'Nguyễn An', 'Nguyễn Bình', '0912345678'],
      ]);
      expect(read('1A-01\tNguyễn An\n1A-02\tTrần Bé'), [
        ['1A-01', 'Nguyễn An', '', ''],
        ['1A-02', 'Trần Bé', '', ''],
      ]);
      expect(read(' \n\t\n'), isEmpty);
    });

    test('Mã tự tạo không trùng và dễ đọc', () {
      final codes = {for (var i = 0; i < 500; i++) newStudentCode()};
      expect(codes, hasLength(500));
      expect(
        codes.every((c) => RegExp(r'^HS-[2-9A-HJ-NP-Z]{6}$').hasMatch(c)),
        isTrue,
      );
    });
  });

  testWidgets('Dòng báo hiện ra hay mất đi không làm mất ô đang gõ', (t) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    await _show(
      t,
      StatefulBuilder(
        builder: (context, setState) => PageBody(
          children: [
            const PageHeader(title: 'Trang'),
            if (text.text.length.isEven) const InlineMessage('Sắp hết hàng'),
            SectionCard(
              child: TextField(
                controller: text,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
      ),
    );
    await t.tap(find.byType(TextField));
    await t.pump();
    for (final typed in ['a', 'ao', 'áo ']) {
      // Gõ tiếp vào ô đang có con trỏ, không bấm lại.
      t.testTextInput.enterText(typed);
      await t.pumpAndSettle();
      expect(
        find.text('Sắp hết hàng'),
        typed.length.isEven ? findsOneWidget : findsNothing,
      );
      expect(text.text, typed);
      expect(
        t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue,
      );
    }
  });

  test('Đổi giá theo tiền và phần trăm, làm tròn nghìn, không âm', () {
    expect(PriceChange.same.apply(100000, 125000), 125000);
    expect(PriceChange.add.apply(100000, 5000), 105000);
    expect(PriceChange.subtract.apply(100000, 5000), 95000);
    expect(PriceChange.subtract.apply(3000, 5000), 0);
    expect(PriceChange.addPercent.apply(125000, 750), 134000);
    expect(PriceChange.subtractPercent.apply(125000, 1000), 113000);
    expect(PriceChange.subtractPercent.apply(125000, 10000), 0);
    expect(PriceChange.addPercent.apply(200, 1000), 220);
  });

  test('Mức giảm của thu ngân nhận số lẻ và từ chối ngoài khoảng', () {
    expect(parsePercentInput('7,5'), 7.5);
    expect(parsePercentInput(' 100 '), 100);
    expect(parsePercentInput('0'), 0);
    for (final bad in ['', '-1', '100,1', '1,234', 'mười']) {
      expect(parsePercentInput(bad), isNull);
    }
    expect(percentText(10), '10');
    expect(percentText(7.5), '7,5');
  });

  testWidgets(
    'Thu gộp chia cho hóa đơn cũ trước, thử lại đúng khoản, có phiếu thu',
    (t) async {
      var attempts = 0;
      final api = _Api((uri, body) {
        if (body == null) {
          return {
            'rows': [
              for (final (i, owed) in [(1, 200000), (2, 150000), (3, 90000)])
                {
                  'id': 'd$i',
                  'code': 'HD-CN01-WEB-2026121$i-00$i',
                  'issued_at': '2026-12-1${i}T03:00:00Z',
                  'total': 300000,
                  'outstanding': owed,
                },
            ],
          };
        }
        if (++attempts == 1) throw TimeoutException('QA');
        return {
          for (final key in ['id', 'customer_id', 'amount', 'method'])
            key: body[key],
          'ok': true,
          'document_id': null,
          'customer_name': 'Đại lý Hoa',
          'customer_phone': '0900',
          'user_name': 'Lan',
          'created_at': '2026-12-25T03:00:00Z',
          'remaining': 190000,
          'lines': [
            {
              'code': 'HD-CN01-WEB-20261211-001',
              'amount': 200000,
              'remaining': 0,
            },
            {
              'code': 'HD-CN01-WEB-20261212-002',
              'amount': 50000,
              'remaining': 100000,
            },
          ],
        };
      });
      await _show(
        t,
        _opener(
          (c) => showCollectDialog(c, OpsClient(api), 'c1', 'Đại lý Hoa'),
        ),
        width: 390,
      );
      await _press(t, find.text('Mở'));
      expect(find.textContaining('Thu gộp · còn nợ 440.000'), findsOneWidget);
      await t.enterText(_field('Số tiền thu'), '250000');
      await t.pumpAndSettle();
      expect(find.text('Hóa đơn #001 · trừ 200.000 đ'), findsOneWidget);
      expect(find.text('Hóa đơn #002 · trừ 50.000 đ'), findsOneWidget);
      expect(find.textContaining('Hóa đơn #003 · trừ'), findsNothing);
      expect(find.text('190.000 đ'), findsOneWidget);
      await _press(t, find.text('Thu tiền'));
      expect(find.text('In phiếu thu'), findsNothing);
      await _press(t, find.text('Thử lại cùng khoản thu'));
      expect(api.posts, hasLength(2));
      expect(api.posts.first, equals(api.posts.last));
      expect(api.posts.first, {
        'id': isA<String>(),
        'customer_id': 'c1',
        'expected_debt': 440000,
        'amount': 250000,
        'method': 'cash',
      });
      expect(find.textContaining('Còn nợ 190.000'), findsOneWidget);
      expect(find.text('còn 100.000 đ'), findsOneWidget);
      expect(find.text('In phiếu thu'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Công nợ đổi giữa chừng thì tải lại, không ghi khoản cũ', (
    t,
  ) async {
    var loads = 0;
    final api = _Api((uri, body) {
      if (body != null) {
        throw const CloudError(409, 'DEBT_CHANGED', 'Công nợ vừa thay đổi.');
      }
      loads++;
      return {
        'rows': [
          for (final i in [1, 2])
            {
              'id': 'd$i',
              'code': 'HD-$i',
              'total': 100000,
              'outstanding': loads == 1 ? 100000 : 60000,
            },
        ],
      };
    });
    await _show(
      t,
      _opener((c) => showCollectDialog(c, OpsClient(api), 'c1', 'An')),
    );
    await _press(t, find.text('Mở'));
    await _press(t, find.text('Thu tiền'));
    expect(loads, 2);
    expect(find.textContaining('vừa thay đổi. Kiểm tra lại'), findsOneWidget);
    expect(find.textContaining('Thu gộp · còn nợ 120.000'), findsOneWidget);
    expect(
      t.widget<TextField>(_field('Số tiền thu')).controller!.text,
      '120.000',
    );
    expect(find.text('Thử lại cùng khoản thu'), findsNothing);
    expect(find.text('Thu tiền'), findsOneWidget);
  });

  testWidgets('Thu một hóa đơn mà nơi khác vừa thu thì giữ hóa đơn đang chọn', (
    t,
  ) async {
    var left = 100000;
    final api = _Api((uri, body) {
      if (body != null) {
        left = left == 100000 ? 60000 : 0;
        throw const CloudError(409, 'DEBT_CHANGED', 'Công nợ vừa thay đổi.');
      }
      return {
        'rows': [
          for (final (id, debt) in [
            ('d1', left == 0 ? 0 : 50000),
            ('d2', left),
          ])
            if (debt > 0)
              {
                'id': id,
                'code': 'HD-$id',
                'total': 100000,
                'outstanding': debt,
              },
        ],
      };
    });
    await _show(
      t,
      _opener((c) => showCollectDialog(c, OpsClient(api), 'c1', 'An')),
    );
    await _press(t, find.text('Mở'));
    await _press(t, find.textContaining('còn nợ 100.000'));
    await _press(t, find.text('Thu tiền'));
    expect(api.posts.last, {
      'id': isA<String>(),
      'document_id': 'd2',
      'expected_debt': 100000,
      'amount': 100000,
      'method': 'cash',
    });
    expect(find.textContaining('vừa thay đổi. Kiểm tra lại'), findsOneWidget);
    expect(
      t.widget<TextField>(_field('Số tiền thu')).controller!.text,
      '60.000',
    );
    await _press(t, find.text('Thu tiền'));
    expect(api.posts.last['document_id'], 'd2');
    expect(find.textContaining('Không thu thêm tiền'), findsOneWidget);
    expect(find.text('Thu tiền'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Lịch sử thu gồm cả tiền hoàn và phần trả hàng giảm nợ', (
    t,
  ) async {
    final api = _Api(
      (uri, _) => {
        'document': {
          'id': 'd1',
          'code': 'HD-CN01-WEB-20261211-001',
          'total': 300000,
          'customer_name': 'An',
          'outstanding': 40000,
        },
        'payments': [
          {
            'id': 'p1',
            'amount': 100000,
            'method': 'cash',
            'direction': 'receive',
            'created_at': '2026-12-11T03:00:00Z',
            'user_name': 'Lan',
            'remaining': 200000,
          },
          {
            'id': 'p2',
            'amount': 110000,
            'method': 'bank',
            'direction': 'receive',
            'created_at': '2026-12-20T03:00:00Z',
            'user_name': 'Minh',
            'remaining': 40000,
          },
        ],
        'credits': [
          {
            'id': 'r1',
            'amount': 50000,
            'created_at': '2026-12-15T03:00:00Z',
            'code': 'DT-CN01-WEB-20261215-002',
          },
        ],
      },
    );
    await _show(
      t,
      _opener((c) => showPaymentHistory(c, OpsClient(api), 'd1')),
      width: 390,
    );
    await _press(t, find.text('Mở'));
    final shown = [
      for (final text in [
        'Thu tiền mặt',
        'Giảm nợ do phiếu đổi trả #002',
        'Thu chuyển khoản',
      ])
        t.getTopLeft(find.text(text)).dy,
    ];
    expect(shown, orderedEquals([...shown]..sort()));
    expect(find.byTooltip('In phiếu thu'), findsNWidgets(2));
    expect(find.text('40.000 đ'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Khách đại lý: lọc, đổi loại khách, sửa tên không đụng loại', (
    t,
  ) async {
    final api = _Api((uri, body) {
      if (body != null) {
        return {'id': body['id'] ?? 'new', 'request_id': body['request_id']};
      }
      return {
        'rows': [
          {
            'id': 'c1',
            'name': 'Đại lý Hoa',
            'phone': '0900',
            'kind': 'dealer',
            'lww_key': 'v1',
            'debt': 0,
          },
          if (uri.queryParameters['dealers'] != '1')
            {
              'id': 'c2',
              'name': 'Cô Mai',
              'phone': '0911',
              'kind': 'parent',
              'lww_key': 'v2',
              'debt': 0,
            },
        ],
      };
    });
    await _show(
      t,
      WebCustomersPage(api: api, canCollect: true, canSetDealer: true),
    );
    expect(find.text('Đại lý'), findsOneWidget);
    await _press(t, find.text('Khách đại lý'));
    expect(find.text('Cô Mai'), findsNothing);
    await _press(t, find.text('Khách đại lý'));
    // Sửa tên giữ nguyên loại khách nên không gửi `kind`.
    await _press(t, find.byTooltip('Sửa').first);
    await t.enterText(_field('Tên khách hàng'), 'Đại lý Hoa Mới');
    await _press(t, find.text('Lưu khách hàng'));
    expect(api.posts.single.containsKey('kind'), isFalse);
    await _press(t, find.byTooltip('Sửa').last);
    await _press(t, find.byType(Switch));
    await _press(t, find.text('Lưu khách hàng'));
    expect(api.posts.last, containsPair('kind', 'dealer'));
    expect(api.posts.last, containsPair('base_lww', 'v2'));
  });

  testWidgets('Người không quản lý danh mục không thấy nút đổi loại khách', (
    t,
  ) async {
    final api = _Api(
      (_, _) => {
        'rows': [
          {'id': 'c1', 'name': 'An', 'phone': '', 'kind': 'parent', 'debt': 0},
        ],
      },
    );
    await _show(t, WebCustomersPage(api: api, canCollect: false));
    await _press(t, find.byTooltip('Sửa'));
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets(
    'Bấm khách xem hóa đơn và đơn may, đơn may không có nút đổi trả',
    (t) async {
      final api = _Api((uri, _) {
        final q = uri.queryParameters;
        if (q['id'] == 'm1') {
          return {
            'document': {
              'id': 'm1',
              'code': 'MR-CN01-WEB-20261220-004',
              'type': 'MR',
              'total': 500000,
              'customer_id': 'c1',
              'customer_name': 'An',
            },
            'lines': [
              {
                'name': 'Áo dài',
                'size': 'May',
                'color': 'Trắng',
                'quantity': 1,
                'unit_price': 500000,
                'discount': 0,
              },
            ],
            'payments': [],
            'events': [
              {'type': 'TAILOR_SEWING', 'created_at': '2026-12-21T03:00:00Z'},
            ],
            'outstanding': 0,
          };
        }
        if (uri.path == '/web/invoices') {
          expect(q, {'customer_id': 'c1', 'all': '1'});
          return {
            'rows': [
              {
                'id': 'm1',
                'code': 'MR-CN01-WEB-20261220-004',
                'type': 'MR',
                'issued_at': '2026-12-20T03:00:00Z',
                'total': 500000,
                'outstanding': 0,
              },
            ],
          };
        }
        return {
          'rows': [
            {'id': 'c1', 'name': 'An', 'phone': '0911', 'debt': 0},
          ],
        };
      });
      await _show(
        t,
        WebCustomersPage(
          api: api,
          canCollect: true,
          canReturn: true,
          canVoid: true,
        ),
        width: 390,
      );
      await _press(t, find.text('An'));
      await _press(t, find.text('Đơn may #004'));
      expect(find.text('Áo dài · May/Trắng'), findsOneWidget);
      expect(find.textContaining('Đang may'), findsOneWidget);
      expect(find.text('Đổi/trả'), findsNothing);
      expect(find.text('Hủy hóa đơn'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Đổi giá mọi size: điền nhanh, chỉ gửi size đã đổi', (t) async {
    final api = _Api((uri, body) {
      if (body != null) {
        return {
          'ok': true,
          'id': body['id'],
          'count': (body['prices'] as List).length,
        };
      }
      final product = uri.queryParameters['product_id'];
      return {
        'cursor': '',
        'rows': [
          for (final (id, size, price, active) in [
            ('v1', 'S', 100000, 1),
            ('v2', 'M', 120000, 1),
            ('v3', 'L', 130000, product == null ? 1 : 0),
          ])
            {
              'id': id,
              'product_id': 'p1',
              'name': 'Áo sơ mi',
              'sku': 'A-$size',
              'size': size,
              'color': 'Trắng',
              'price': price,
              'cost': 80000,
              'active': active,
              'product_active': 1,
              'quantity': 9,
              'low_stock_threshold': 5,
              'lww_key': 'lww-$id',
            },
        ],
      };
    });
    await _show(
      t,
      WebCatalogPage(api: api, storeId: 's1', deviceId: 'w1', userId: 'u1'),
    );
    await _press(t, find.text('Đổi giá').first);
    final save = find.widgetWithText(FilledButton, 'Lưu giá');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await _press(t, find.byType(DropdownButtonFormField<PriceChange>));
    await _press(t, find.text('Tăng theo phần trăm').last);
    await t.enterText(_field('Phần trăm'), '10');
    // Size ngừng bán không được chọn sẵn.
    await _press(t, find.text('Điền 2 size'));
    await _press(t, find.text('Điền 2 size'));
    expect(find.text('110.000'), findsOneWidget);
    expect(find.text('132.000'), findsOneWidget);
    expect(find.text('130.000'), findsOneWidget);
    await t.enterText(_field('Giá bán').first, '105000');
    await t.pumpAndSettle();
    await _press(t, find.text('Lưu giá 2 size'));
    expect(api.posts.single, {
      'id': isA<String>(),
      'product_id': 'p1',
      'reason': 'Điều chỉnh giá',
      'prices': [
        {'id': 'v1', 'price': 105000, 'cost': 80000, 'base_lww': 'lww-v1'},
        {'id': 'v2', 'price': 132000, 'cost': 80000, 'base_lww': 'lww-v2'},
      ],
    });
    expect(find.text('Đã đổi giá 2 size.'), findsOneWidget);
    expect(find.byType(OpsDialog), findsNothing);
  });

  testWidgets('Hộp đổi giá vừa màn 390 px và báo khi bán dưới giá vốn', (
    t,
  ) async {
    final api = _Api(
      (_, _) => {
        'rows': [
          {
            'id': 'v1',
            'sku': 'AO-SO-MI-TRUONG-TIEU-HOC-S',
            'size': 'S',
            'color': 'Trắng sọc xanh',
            'price': 100000,
            'cost': 80000,
            'active': 1,
            'lww_key': 'k',
          },
        ],
      },
    );
    await _show(
      t,
      _opener(
        (c) => showDialog<Object>(
          context: c,
          builder: (_) => PriceDialog(
            client: OpsClient(api),
            productId: 'p1',
            name: 'Áo sơ mi trắng học sinh nam',
          ),
        ),
      ),
      width: 390,
    );
    await _press(t, find.text('Mở'));
    await t.ensureVisible(_field('Giá bán'));
    await t.enterText(_field('Giá bán'), '70000');
    await t.pumpAndSettle();
    expect(find.textContaining('thấp hơn giá vốn'), findsOneWidget);
    await t.enterText(_field('Giá bán'), '');
    await t.pumpAndSettle();
    await _press(t, find.textContaining('Lưu giá'));
    expect(find.textContaining('Nhập đủ giá bán'), findsOneWidget);
    expect(api.posts, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Nhập lớp 60 em: gửi hai đợt, đợt sau lỗi thì chỉ còn phần chưa lưu',
    (t) async {
      var refuse = true;
      final api = _Api((uri, body) {
        if (body != null) {
          final students = body['students'] as List;
          if (students.length < importBatch && refuse) {
            refuse = false;
            throw const CloudError(
              409,
              'STUDENT_CODE',
              'Mã học sinh đã được dùng: A55.',
            );
          }
          return {
            'ok': true,
            'id': (students.first as Map)['student_id'],
            'request_id': body['id'],
          };
        }
        return {
          'schools': [
            {'id': 's1', 'name': 'Trường QA', 'level': 'Tiểu học', 'active': 1},
          ],
          'classes': [
            {
              'id': 'k1',
              'school_id': 's1',
              'school_name': 'Trường QA',
              'name': '1A',
              'academic_year': '2026–2027',
              'active': 1,
              'student_count': 0,
            },
          ],
          'students': [],
        };
      });
      await _show(t, WebSchoolsPage(api: api, canEdit: true));
      await _press(t, find.text('Nhập danh sách lớp'));
      await _press(t, find.byType(DropdownButtonFormField<String>).last);
      await _press(t, find.textContaining('1A · Trường QA').last);
      await t.enterText(
        _field('Dán danh sách từ Excel'),
        [
          'Mã\tHọ tên',
          for (var i = 1; i <= 60; i++) '${i == 1 ? '' : 'A$i'}\tEm $i',
        ].join('\n'),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Đọc được 60 học sinh'), findsOneWidget);
      expect(find.text('Tự tạo'), findsOneWidget);
      await _press(t, find.text('Thêm 60 học sinh'));
      expect(api.posts, hasLength(2));
      expect(find.textContaining('A55'), findsWidgets);
      expect(find.textContaining('Đã thêm 50 học sinh'), findsOneWidget);
      final left = t
          .widget<TextField>(_field('Dán danh sách từ Excel'))
          .controller!
          .text
          .split('\n');
      expect(left.first, 'Mã\tHọ tên');
      expect(left[1], 'A51\tEm 51');
      expect(left, hasLength(11));
      await _press(t, find.text('Thêm 10 học sinh'));
      expect(api.posts, hasLength(3));
      expect(api.posts.last['class_id'], 'k1');
      final first = (api.posts.first['students'] as List).first as Map;
      expect(first['code'], startsWith('HS-'));
      expect(first['parent_name'], 'Phụ huynh em Em 1');
      expect(find.text('Đã thêm 60 học sinh.'), findsOneWidget);
      expect(find.byType(OpsDialog), findsNothing);
    },
  );

  testWidgets(
    'Thông tin cửa hàng: lưu đúng phiên bản, nơi khác sửa thì tải lại',
    (t) async {
      var stale = '';
      final saved = <String, Object?>{
        'name': 'Cửa hàng 1',
        'code': 'NT-CN01',
        'address': '12 Trần Phú',
        'phone': '0900',
        'slip_note': '',
        'cashier_discount_percent': 10,
        'lww_key': null,
        'can_edit': true,
      };
      late final _Api api;
      api = _Api((uri, body) {
        if (body == null) return {...saved};
        if (stale.isNotEmpty) {
          throw CloudError(409, stale, 'Vừa được sửa ở nơi khác.');
        }
        saved
          ..addAll(body)
          ..remove('id')
          ..['lww_key'] = 'v${api.posts.length}';
        return {...saved};
      });
      await _show(t, WebStorePage(api: api), width: 390);
      expect(
        t.widget<TextField>(_field('Địa chỉ')).controller!.text,
        '12 Trần Phú',
      );
      await t.enterText(_field('Giảm tối đa trên tiền hàng'), '120');
      await _press(t, find.text('Lưu thông tin'));
      expect(find.textContaining('từ 0 đến 100%'), findsOneWidget);
      expect(api.posts, isEmpty);
      await t.enterText(_field('Giảm tối đa trên tiền hàng'), '7,5');
      await t.enterText(
        _field('Lời nhắn cuối phiếu'),
        'Đổi size trong 7 ngày.',
      );
      await _press(t, find.text('Lưu thông tin'));
      expect(api.posts.single, {
        'id': isA<String>(),
        'address': '12 Trần Phú',
        'phone': '0900',
        'slip_note': 'Đổi size trong 7 ngày.',
        'cashier_discount_percent': 7.5,
        'base_lww': null,
      });
      expect(find.textContaining('Đã lưu.'), findsOneWidget);
      for (final code in ['STALE_EDIT', 'IDEMPOTENCY_CONFLICT']) {
        stale = code;
        await t.enterText(_field('Địa chỉ'), 'Nơi khác');
        await _press(t, find.text('Lưu thông tin'));
        expect(api.posts.last['base_lww'], 'v1');
        await t.enterText(_field('Địa chỉ'), 'Nơi khác nữa');
        await t.pumpAndSettle();
        await _press(t, find.text('Tải lại'));
        expect(
          t.widget<TextField>(_field('Địa chỉ')).controller!.text,
          '12 Trần Phú',
        );
      }
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Quầy chặn chuyển khoản dư và nhắc bảng giá đại lý', (t) async {
    final api = _Api((uri, body) {
      if (body != null) {
        return {
          'quote': {
            'subtotal': 80000,
            'promotion_discount': 0,
            'total': 80000,
            'variants': [
              {'id': 'v1', 'price': 100000},
            ],
          },
        };
      }
      return switch (uri.path) {
        '/web/sell/products' => {
          'rows': [
            {
              'id': 'v1',
              'product_id': 'p1',
              'name': 'Áo sơ mi',
              'size': 'M',
              'color': 'Trắng',
              'sku': 'A-M',
              'price': 100000,
              'device_quantity': 5,
              'reserved_quantity': 0,
            },
          ],
        },
        '/web/rules' => {
          'rows': [
            {
              'id': 'dealer-list',
              'name': 'Giá sỉ',
              'kind': 'price_list',
              'customer_kind': 'dealer',
              'school_only': false,
            },
          ],
        },
        '/web/customers' => {
          'rows': [
            {
              'id': 'c1',
              'name': 'Đại lý Hoa',
              'phone': '0900',
              'kind': 'dealer',
              'debt': 0,
            },
          ],
        },
        _ => {'rows': [], 'schools': []},
      };
    });
    await _show(t, WebPosPage(api: api));
    await _press(t, find.byKey(const ValueKey('size-v1')));
    // Khách lẻ không thấy bảng giá sỉ.
    await _press(t, find.text('Ưu đãi'));
    expect(find.text('Bảng giá'), findsNothing);
    await _press(t, find.byType(DropdownButtonFormField<String>).last);
    await _press(t, find.text('Chuyển khoản').last);
    await t.enterText(_field('Đã nhận'), '150000');
    await t.pumpAndSettle();
    expect(find.textContaining('vượt tổng hóa đơn 50.000'), findsOneWidget);
    await _press(t, find.textContaining('Thanh toán 100.000'));
    expect(api.posts, isEmpty);
    await _press(t, find.text('Vừa đủ'));
    expect(find.textContaining('vượt tổng hóa đơn'), findsNothing);
    await _press(t, find.text('Thêm khách hàng'));
    await t.enterText(_field('Số điện thoại'), '0900');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await _press(t, find.text('Chọn'));
    expect(find.textContaining('theo giá bán lẻ'), findsOneWidget);
    await _press(t, find.text('Dùng Giá sỉ'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(api.posts.single['price_list_id'], 'dealer-list');
    expect(find.textContaining('theo giá bán lẻ'), findsNothing);
    expect(find.textContaining('Thanh toán 80.000'), findsOneWidget);
    // Bỏ khách đại lý thì bỏ luôn giá sỉ.
    await _press(t, find.text('Đổi khách'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(find.textContaining('Thanh toán 100.000'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  test(
    'Dựng được mọi loại phiếu với địa chỉ và lời nhắn của cửa hàng',
    () async {
      const store = SlipStore(
        name: 'Cửa hàng 1 - NT-CN01',
        address: '12 Trần Phú, Phường 4, Quận 5',
        phone: '0900 111 222',
        note: 'Đổi size trong 7 ngày.\nGiữ phiếu khi đổi hàng.',
      );
      final item = {
        'variant_id': 'v1',
        'name': 'Áo sơ mi học sinh',
        'size': 'M',
        'color': 'Trắng',
        'unit': 'cái',
        'quantity': 2,
        'unit_price': 125000,
      };
      final slips = {
        'mau': sampleSlip,
        'thu': collectionSlip(
          customer: 'Đại lý Hoa',
          phone: '0900',
          at: '2026-12-25T03:00:00Z',
          method: 'bank',
          collector: 'Lan',
          remaining: 190000,
          lines: [
            for (var i = 1; i <= 3; i++)
              {
                'code': 'HD-CN01-WEB-2026121$i-00$i',
                'amount': 100000,
                'remaining': i == 3 ? 90000 : 0,
              },
          ],
        ),
        'giu': reservationSlip({
          'document': {
            'code': 'DH-CN01-WEB-20261225-007',
            'issued_at': '2026-12-25T03:00:00Z',
            'expires_at': '2026-12-26T03:00:00Z',
            'customer_name': 'Cô Mai',
            'customer_phone': '0911',
            'notes': 'Chiều ghé lấy',
            'total': 250000,
          },
          'lines': [item],
        }),
        'chuyen': transferSlip(
          code: 'CK-CN01-WEB-20261225-003',
          at: '2026-12-25T03:00:00Z',
          from: 'CN01 · Quầy Web',
          to: 'NT-CN02 · Quầy B',
          notes: 'Bổ sung size M',
          items: [for (var i = 0; i < 40; i++) item],
        ),
        'nhan': transferSlip(
          code: 'CK-CN01-WEB-20261225-003',
          at: '2026-12-25T03:00:00Z',
          from: 'CN01 · Quầy Web',
          to: 'NT-CN02 · Quầy B',
          items: [item],
          received: {'v1': 1},
        ),
      };
      for (final MapEntry(key: name, value: slip) in slips.entries) {
        final bytes = await buildSlip(slip, store);
        expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
        await _keep('phieu-$name', bytes);
      }
      expect(slips['thu']!.total!.$2, vnd(300000));
      expect(slips['chuyen']!.tables.single.rows.first.last, '');
      expect(slips['nhan']!.tables.single.rows.single.last, '1');
      expect(const SlipStore().closing, 'Cảm ơn quý phụ huynh!');
    },
  );
}
