import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_customers_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_schools_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_labels_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_debts_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_invoices_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_pos_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_returns_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_reservations_page.dart';

import 'package:ngoc_thanh_pos/features/web/web_stock_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_transfers_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_tailoring_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_sizes_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_tailoring_rules_page.dart';
import 'package:printing/printing.dart';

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
    'Chọn khách ở trang sau, tra đúng số điện thoại và bỏ phản hồi cũ',
    (t) async {
      await _wide(t);
      t.view.physicalSize = const Size(320, 750);
      final old = Completer<Map<String, Object?>>();
      var attempts = 0;
      final api = _FakeApi((path, body) {
        final q = Uri.parse(path).queryParameters;
        expect(q['picker'], '1');
        if (q['search'] == '0900' && ++attempts == 1) {
          throw TimeoutException('QA');
        }
        if (q['page'] == '2') return old.future;
        return {
          'has_more': q['search'] == 'Đặng',
          'rows': [
            {
              'id': 'k1',
              'name': q['search'] == '0900' ? 'Khách đúng' : 'Đặng An',
              'phone': q['search'] == '0900' ? '0900' : '0123',
              'debt': 1000,
            },
          ],
        };
      });
      addTearDown(api.close);
      final choice = CustomerChoice();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CustomerPicker(
                client: OpsClient(api),
                choice: choice,
                onChanged: () {},
              ),
            ),
          ),
        ),
      );
      await t.enterText(find.byType(TextField).first, 'Đặng');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Trang tiếp'));
      await t.pump();
      expect(Uri.parse(api.calls.last.$1).queryParameters['page'], '2');
      await t.enterText(find.byType(TextField).last, '0900');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.text('Tra lại khách'), findsOneWidget);
      await t.tap(find.text('Tra lại khách'));
      await t.pumpAndSettle();
      old.complete({
        'rows': [
          {'id': 'stale', 'name': 'Khách cũ'},
        ],
      });
      await t.pumpAndSettle();
      expect(find.text('Khách cũ'), findsNothing);
      expect(find.text('Khách đúng'), findsOneWidget);
      await t.tap(find.text('Chọn'));
      await t.pumpAndSettle();
      expect(choice.id, 'k1');
      expect(choice.phone, '0900');
      await t.tap(find.text('Đổi khách'));
      await t.pumpAndSettle();
      expect(choice.isEmpty, isTrue);
      expect(find.byTooltip('Trang tiếp'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Tem 320 px chọn hàng hết tồn, chặn mã trống và đổi mặt hàng', (
    t,
  ) async {
    await _wide(t);
    t.view.physicalSize = const Size(320, 850);
    final api = _FakeApi(
      (path, body) => {
        'rows': [
          {
            'id': 'v1',
            'name': 'Áo đồng phục học sinh trường tiểu học',
            'color': 'Trắng',
            'size': 'M',
            'sku': 'SM',
            'device_quantity': 0,
            'price': 100000,
          },
        ],
      },
    );
    addTearDown(api.close);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebLabelsPage(api: api)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('size-v1')));
    await t.pumpAndSettle();
    expect(find.textContaining('chưa có mã vạch'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Xem trước'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(
            find.ancestor(
              of: find.text('Xem trước'),
              matching: find.bySubtype<FilledButton>(),
            ),
          )
          .onPressed,
      isNull,
    );
    await t.scrollUntilVisible(
      find.byTooltip('Bỏ dòng'),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Bỏ dòng'));
    await t.pumpAndSettle();
    expect(find.textContaining('chưa có mã vạch'), findsNothing);
    expect(
      t.widget<OutlinedButton>(find.byKey(const ValueKey('size-v1'))).onPressed,
      isNotNull,
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('Chọn nhiều size, đặt số tem theo tồn và chặn quá 500 tem', (
    t,
  ) async {
    await _wide(t);
    t.view.physicalSize = const Size(1280, 1600);
    final api = _FakeApi(
      (path, body) => {
        'rows': [
          for (final (id, stock) in [('S', 12), ('M', 0), ('L', 495)])
            {
              'id': id,
              'product_id': 'p1',
              'name': 'Áo sơ mi',
              'color': 'Trắng',
              'size': id,
              'sku': 'AO-$id',
              'barcode': '200000000000$stock',
              'price': 100000,
              'device_quantity': stock,
            },
        ],
      },
    );
    addTearDown(api.close);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebLabelsPage(api: api)),
      ),
    );
    await t.pumpAndSettle();
    for (final id in ['S', 'M', 'L']) {
      await t.tap(find.byKey(ValueKey('size-$id')));
      await t.pumpAndSettle();
    }
    expect(find.text('Đã chọn 3 size · 3 tem'), findsOneWidget);
    await t.tap(find.text('Số bản theo tồn quầy'));
    await t.pumpAndSettle();
    expect(find.text('Đã chọn 3 size · 508 tem'), findsOneWidget);
    expect(find.textContaining('tối đa 500 tem'), findsOneWidget);
    Finder preview() => find.ancestor(
      of: find.text('Xem trước'),
      matching: find.bySubtype<FilledButton>(),
    );
    expect(t.widget<FilledButton>(preview()).onPressed, isNull);
    await t.tap(find.byTooltip('Bỏ dòng').last);
    await t.pumpAndSettle();
    expect(find.text('Đã chọn 2 size · 13 tem'), findsOneWidget);
    expect(t.widget<FilledButton>(preview()).onPressed, isNotNull);

    // Chỉ dựng tem đầu của từng size, tệp in vẫn đủ số bản.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('net.nfet.printing'),
      (call) async =>
          call.method == 'printingInfo' ? {'canRaster': true} : null,
    );
    await t.tap(find.text('Xem trước'));
    for (var i = 0; i < 100 && !t.any(find.byType(PdfPreview)); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    final sheet = t.widget<PdfPreview>(find.byType(PdfPreview));
    expect(sheet.pages, [0, 12]);
    expect(sheet.dpi, closeTo(304.8, .1));
    expect(find.textContaining('có đủ 13 tem'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Sửa khổ tem sau lỗi bỏ thông báo cũ và cho nhập lại', (t) async {
    await _wide(t);
    final api = _FakeApi(
      (path, body) => {
        'rows': [
          {
            'id': 'tem',
            'name': 'Đồng phục',
            'barcode': '01234',
            'color': 'Trắng',
            'size': 'M',
            'sku': 'SM',
            'price': 100000,
          },
        ],
      },
    );
    addTearDown(api.close);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebLabelsPage(api: api)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('size-tem')));
    await t.pumpAndSettle();
    final width = find.widgetWithText(TextField, 'Rộng (mm)');
    await t.enterText(width, '10');
    await t.tap(find.text('Xem trước'));
    await t.pumpAndSettle();
    expect(find.textContaining('1–500 bản'), findsOneWidget);
    await t.enterText(width, '40');
    await t.pumpAndSettle();
    expect(find.textContaining('1–500 bản'), findsNothing);
    expect(find.text('In'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('Lọc học sinh theo lớp và bỏ lớp khi đổi trường', (t) async {
    await _wide(t);
    final api = _FakeApi(
      (path, body) => {
        'schools': [
          {'id': 's1', 'name': 'Trường QA', 'active': 1},
        ],
        'classes': [
          {
            'id': 'c1',
            'name': '3A',
            'school_id': 's1',
            'school_name': 'Trường QA',
            'academic_year': '2026-2027',
            'active': 1,
          },
        ],
        'students': [],
      },
    );
    addTearDown(api.close);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebSchoolsPage(api: api, canEdit: false)),
      ),
    );
    await t.pumpAndSettle();
    Future<void> choose(String label, String value) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
      await t.tap(find.text(value).last);
      await t.pumpAndSettle();
    }

    await choose('Tất cả trường', 'Trường QA');
    await choose('Tất cả lớp', '3A · 2026-2027');
    expect(Uri.parse(api.calls.last.$1).queryParameters, {
      'school_id': 's1',
      'class_id': 'c1',
    });
    await choose('Trường QA', 'Tất cả trường');
    expect(Uri.parse(api.calls.last.$1).queryParameters, isEmpty);
    expect(find.text('Tất cả lớp'), findsNothing);
  });

  for (final school in [true, false]) {
    testWidgets(
      'Tìm ${school ? "học sinh" : "khách"} giữ kết quả mới khi phản hồi cũ đến muộn',
      (t) async {
        await _wide(t);
        final stale = Completer<Map<String, Object?>>();
        Map<String, Object?> result(String name) => {
          'schools': [],
          'classes': [],
          (school ? 'students' : 'rows'): [
            {
              'id': 'c1',
              'name': name,
              'phone': '090',
              'active': 1,
              'student_code': 'HS001',
              'parent_name': 'Mẹ',
              'school_name': 'Trường QA',
              'class_name': 'Lớp 3',
            },
          ],
        };
        final api = _FakeApi((path, body) {
          final keyword = Uri.parse(path).queryParameters['search'];
          if (keyword == 'cu') return stale.future;
          return result(keyword == 'moi' ? 'Kết quả mới' : 'Ban đầu');
        });
        addTearDown(api.close);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: school
                  ? WebSchoolsPage(api: api, canEdit: false)
                  : WebCustomersPage(api: api, canCollect: true),
            ),
          ),
        );
        await t.pumpAndSettle();
        final field = find.byType(TextField).first;
        for (final text in ['cu', 'moi']) {
          await t.enterText(field, text);
          await t.pump(const Duration(milliseconds: 400));
          await t.pump();
        }
        expect(api.calls, hasLength(3));
        expect(find.textContaining('Kết quả mới'), findsWidgets);
        stale.complete(result('Kết quả cũ'));
        await t.pumpAndSettle();
        expect(find.textContaining('Kết quả cũ'), findsNothing);
        expect(find.textContaining('Kết quả mới'), findsWidgets);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'Kho lọc ở máy chủ, chuyển trang giữ bộ lọc và không hiện số liệu cũ khi lỗi',
    (t) async {
      await _wide(t);
      final api = _FakeApi((path, body) {
        final q = Uri.parse(path).queryParameters;
        if (q['search'] == 'loi') throw StateError('Mất kết nối QA');
        final next = q['page'] == '2';
        return {
          'rows': [
            {
              'id': 'v',
              'sku': next ? 'SKU-2' : 'SKU-1',
              'name': 'Áo',
              'color': 'Xanh',
              'size': 'M',
              'store_quantity': 3,
              'device_quantity': 3,
              'reserved_quantity': 1,
              'low_stock_threshold': 5,
            },
          ],
          'has_more': !next,
        };
      });
      addTearDown(api.close);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebStockPage(api: api, canWrite: true)),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Chỉ hàng sắp hết'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Trang tiếp'));
      await t.pumpAndSettle();
      expect(Uri.parse(api.calls.last.$1).queryParameters, {
        'page': '2',
        'low': '1',
      });
      expect(find.textContaining('SKU-2'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'loi');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(Uri.parse(api.calls.last.$1).queryParameters, {
        'search': 'loi',
        'low': '1',
      });
      expect(find.textContaining('SKU-2'), findsNothing);
      expect(find.textContaining('Mất kết nối QA'), findsOneWidget);
    },
  );

  testWidgets(
    'Màn hình 320 px hiển thị nợ lớn và gửi lại đúng một mã khách sau mất phản hồi',
    (t) async {
      await _wide(t);
      t.view.physicalSize = const Size(320, 780);
      final sent = <Map<String, Object?>>[];
      final api = _FakeApi((path, body) {
        if (body == null) {
          return {
            'rows': [
              {
                'id': 'old',
                'name': 'Khách có công nợ dài',
                'phone': '0909',
                'debt': 999999999,
              },
            ],
          };
        }
        sent.add(body);
        if (sent.length == 1) throw TimeoutException('chờ');
        return {'id': 'customer-1', 'request_id': body['request_id']};
      });
      addTearDown(api.close);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebCustomersPage(api: api, canCollect: true)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Thu nợ'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Thêm khách'));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'Tên khách hàng'),
        'Khách QA',
      );
      await t.tap(find.text('Lưu khách hàng'));
      await t.pumpAndSettle();
      expect(find.textContaining('tránh tạo trùng'), findsOneWidget);
      await t.tap(find.text('Thử lưu lại'));
      await t.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(sent[0]['request_id'], isNotEmpty);
      expect(sent[0], sent[1]);
      expect(find.text('Đã lưu khách hàng.'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Quét mã vạch chính xác thắng các SKU trùng một phần', (t) async {
    await _wide(t);
    final api = _FakeApi(
      (path, body) => {
        'rows': [
          for (final code in ['OTHER', '0008'])
            {
              'id': code,
              'barcode': code,
              'name': 'Áo',
              'color': 'Xanh',
              'size': 'M',
              'price': 50000,
              'sku': 'SKU-0008-$code',
              'device_quantity': 2,
              'reserved_quantity': 0,
            },
        ],
      },
    );
    addTearDown(api.close);
    final picked = <Object?>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductPicker(
            client: OpsClient(api),
            onPick: (row) => picked.add(row['id']),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '0008');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(picked, ['0008']);
    expect(Uri.parse(api.calls.last.$1).queryParameters['scan'], '1');
    expect(find.text('Không có sản phẩm phù hợp.'), findsNothing);
    expect(find.byKey(const ValueKey('size-0008')), findsOneWidget);
    expect(find.textContaining('nhiều kết quả'), findsNothing);
  });

  for (final transfer in [false, true]) {
    testWidgets(
      'Chọn bảng size ${transfer ? "chuyển kho" : "giữ hàng"} ở 390 px tôn trọng số đang giữ',
      (t) async {
        await _wide(t);
        t.view.physicalSize = const Size(390, 844);
        final api = _FakeApi((path, body) {
          if (path.startsWith(transfer ? '/web/stock' : '/web/sell/products')) {
            return {
              'rows': [
                for (final size in ['S', 'M', 'L'])
                  {
                    'product_id': 'shirt',
                    'id': size,
                    'size': size,
                    'color': 'Trắng',
                    'sku': 'SH-$size',
                    'name': 'Áo sơ mi trắng học sinh nam',
                    'price': 125000,
                    'device_quantity': 3,
                    'reserved_quantity': size == 'S' ? 3 : 1,
                  },
              ],
            };
          }
          if (path == '/web/transfers?waiting=1' && body == null) {
            return {
              'targets': [
                {
                  'store_id': 'qa2',
                  'device_id': 'qa2-counter',
                  'store_name': 'Cửa hàng QA',
                  'store_code': '02',
                  'device_name': 'Web',
                  'device_code': 'W2',
                },
              ],
            };
          }
          if (body != null) {
            if (transfer) {
              return {'id': body['id'], 'code': 'CK-QA', 'dispatched': true};
            }
            return {
              'document_id': body['id'],
              'code': 'DH-QA',
              'expires_at': '2027-01-01T00:00:00Z',
            };
          }
          if (path.startsWith('/web/reservations?id=')) {
            return {
              'document': {
                'id': Uri.parse(path).queryParameters['id'],
                'code': 'DH-CN01-WEB-20261225-007',
                'total': 375000,
                'customer_name': 'Khách thử',
                'state': 'active',
                'own': true,
              },
              'lines': [
                {
                  'name': 'Áo sơ mi',
                  'size': 'M',
                  'color': 'Trắng',
                  'quantity': 2,
                  'unit_price': 125000,
                },
              ],
            };
          }
          return {'rows': []};
        });
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: transfer
                  ? WebTransfersPage(api: api)
                  : WebReservationsPage(
                      api: api,
                      canSell: true,
                      onDeliver: (_) {},
                    ),
            ),
          ),
        );
        await t.pumpAndSettle();
        Future<void> press(Finder f) async {
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
        }

        await press(find.text(transfer ? 'Chuyển hàng đi' : 'Giữ hàng mới'));
        if (transfer) {
          await press(find.text('Nơi nhận').first);
          await press(find.textContaining('Cửa hàng QA').last);
        } else {
          final name = find.widgetWithText(
            TextField,
            'Tên khách hàng (bắt buộc)',
          );
          await t.enterText(name, 'Khách thử');
          await t.pump(const Duration(milliseconds: 500));
          await t.pumpAndSettle();
        }
        Finder size(String n) => find.byKey(ValueKey('size-$n'));
        expect(t.widget<OutlinedButton>(size('S')).onPressed, isNull);
        await press(size('M'));
        if (!transfer) await press(size('M'));
        expect(t.widget<OutlinedButton>(size('M')).onPressed, isNull);
        if (!transfer) {
          expect(
            t
                .widget<IconButton>(
                  find.widgetWithIcon(IconButton, Icons.add_circle_outline),
                )
                .onPressed,
            isNull,
          );
        }
        await press(size('L'));
        if (transfer) {
          final note = find.widgetWithText(TextField, 'Lý do chuyển');
          await t.ensureVisible(note);
          await t.enterText(note, 'QA hai size');
        }
        await press(
          find.widgetWithText(
            FilledButton,
            transfer ? 'Xác nhận chuyển kho' : 'Giữ hàng',
          ),
        );
        final post = api.calls.where((c) => c.$2 != null).single;
        expect(post.$2!['items'], [
          {'variant_id': 'M', 'quantity': transfer ? 1 : 2},
          {'variant_id': 'L', 'quantity': 1},
        ]);
        if (!transfer) {
          // Phiếu vừa giữ mở sẵn để in cho khách.
          expect(find.textContaining('Đã giữ hàng'), findsOneWidget);
          expect(find.text('Áo sơ mi · M/Trắng'), findsOneWidget);
          expect(find.text('In phiếu giữ'), findsOneWidget);
          await press(find.text('Đóng'));
        }
        expect(find.byType(OpsDialog), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Tiền VND phân nhóm khi gõ, dán và sửa giữa chuỗi, số món vẫn là số nguyên',
    (t) async {
      final money = TextEditingController();
      final quantity = TextEditingController();
      addTearDown(money.dispose);
      addTearDown(quantity.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                MoneyField(controller: money, label: 'Tiền'),
                MoneyField(controller: quantity, label: 'Số món', money: false),
              ],
            ),
          ),
        ),
      );
      final field = find.widgetWithText(TextField, 'Tiền');
      await t.enterText(field, '1234000 đ');
      expect(money.text, '1.234.000');
      t.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '1.294.000',
          selection: TextSelection.collapsed(offset: 4),
        ),
      );
      await t.pump();
      expect(money.text, '1.294.000');
      expect(money.selection.baseOffset, 4);
      await t.enterText(field, '-15000');
      expect(money.text, '1.294.000');
      await t.enterText(field, '25.000,50 đ');
      expect(money.text, '1.294.000');
      await t.enterText(field, '0001294000');
      expect(money.text, '1.294.000');
      expect(money.selection.baseOffset, money.text.length);
      await t.enterText(find.widgetWithText(TextField, 'Số món'), '10000');
      expect(quantity.text, '10000');
      expect(parseVnd(money.text), 1294000);
    },
  );

  test('Phản hồi phải khớp đúng phiếu, tiền thu, nợ và tiền thừa', () async {
    final body = <String, Object?>{
      'id': 'qa',
      'received': 150000,
      'expected_total': 125000,
    };
    final ok = <String, Object?>{
      'document_id': 'qa',
      'code': 'MR-01',
      'total': 125000,
      'paid': 125000,
      'debt': 0,
      'change': 25000,
    };
    for (final operation in [WebOperation.sale, WebOperation.tailor]) {
      expect(operation.confirmed(body, ok), isTrue);
      for (final field in ok.keys) {
        expect(
          operation.confirmed(body, {...ok, field: null}),
          isFalse,
          reason: field,
        );
      }
    }
    expect(WebOperation.hold.confirmed(body, ok), isFalse);
    expect(
      WebOperation.hold.confirmed(body, {
        ...ok,
        'expires_at': '2027-01-01T02:00:00Z',
      }),
      isTrue,
    );
    final transfer = {'id': 'qa', 'code': 'CK-01'};
    expect(WebOperation.send.confirmed(body, transfer), isFalse);
    expect(
      WebOperation.send.confirmed(body, {...transfer, 'dispatched': true}),
      isTrue,
    );
    expect(WebOperation.receive.confirmed(body, transfer), isTrue);
    expect(
      WebOperation.receive.confirmed(body, {...transfer, 'id': 'khac'}),
      isFalse,
    );
  });

  test(
    'Giữ nội dung ban đầu sau mất mạng, phân biệt phiếu trùng với sai số lượng',
    () async {
      final submission = PendingSubmission(WebOperation.stock);
      var calls = 0;
      final api = _FakeApi((path, body) {
        calls++;
        if (calls == 1) throw TimeoutException('QA');
        if (calls == 2) return {'ok': true, 'id': 'khac'};
        if (calls == 3) {
          throw const CloudError(409, 'STOCK_CONFLICT', 'Tồn không đủ');
        }
        throw const CloudError(409, 'STOCK_REQUEST_CONFLICT', 'Sai phiếu');
      });
      final client = OpsClient(api);
      Future<void> attempt(int count) async {
        await expectLater(
          submission.post(client, {'id': 'qa', 'count': count}),
          throwsA(anything),
        );
      }

      await attempt(1);
      expect(submission.pending, isTrue);
      await attempt(2);
      expect(submission.pending, isTrue);
      await attempt(3);
      expect(submission.pending, isFalse);
      expect(api.calls.map((c) => c.$2!['count']), [1, 1, 1]);
      await attempt(4);
      expect(api.calls.last.$2!['count'], 4);
      expect(submission.pending, isTrue);
      expect(submission.conflict, isTrue);
    },
  );

  testWidgets(
    'Bảng size mobile dùng đúng đơn vị và bỏ gợi ý cũ khi sửa số đo',
    (t) async {
      await _wide(t);
      t.view.physicalSize = const Size(320, 800);
      final api = _FakeApi(
        (path, body) => {
          'rows': [
            {'id': 'unused', 'name': 'Cũ', 'active': 0, 'bands': []},
            {
              'id': 'school',
              'name': 'Đồng phục',
              'active': 1,
              'bands': [
                {
                  'size': 'M',
                  'height_min': 1450,
                  'height_max': 1565,
                  'weight_min': 38000,
                  'weight_max': 45500,
                },
                {
                  'size': 'L',
                  'height_min': 1565,
                  'height_max': 1650,
                  'weight_min': 45500,
                  'weight_max': 55000,
                },
              ],
            },
          ],
        },
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebSizesPage(api: api, canEdit: false)),
        ),
      );
      await t.pumpAndSettle();
      final h = find.widgetWithText(TextField, 'Chiều cao (cm)'),
          w = find.widgetWithText(TextField, 'Cân nặng (kg)');
      await t.enterText(h, '156,5');
      await t.enterText(w, '45,5');
      await t.tap(find.text('Gợi ý'));
      await t.pumpAndSettle();
      expect(find.textContaining('M, L'), findsOneWidget);
      await t.enterText(w, '46');
      await t.pumpAndSettle();
      expect(find.textContaining('M, L'), findsNothing);
      await t.tap(find.text('Gợi ý'));
      await t.pumpAndSettle();
      expect(find.text('Gợi ý size: L'), findsOneWidget);
      expect(api.calls.where((c) => c.$2 != null), isEmpty);
    },
  );

  testWidgets('Tạo bảng phụ thu 390 px giữ ngưỡng, bậc và hai tùy chọn riêng', (
    t,
  ) async {
    await _wide(t);
    t.view.physicalSize = const Size(390, 844);
    final api = _FakeApi(
      (path, body) => body == null
          ? {'rows': []}
          : {'ok': true, 'id': body['rule_id'], 'request_id': body['id']},
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebTailoringRulesPage(api: api, canEdit: true)),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final button = find.text(label);
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pumpAndSettle();
    }

    Future<void> enter(String label, String value) async {
      final field = find.widgetWithText(TextField, label).last;
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      await t.enterText(field, value);
      await t.pumpAndSettle();
    }

    await tap('Thêm bảng phụ thu');
    await enter('Tên bảng phụ thu', 'QA');
    await enter('Phí may cơ bản mỗi sản phẩm', '35000');
    await tap('Thêm mức số đo');
    await enter('Vượt mức (cm)', '80,5');
    await enter('Mỗi bậc (cm)', '1,5');
    await enter('Thu thêm', '5000');
    for (final x in [('Thêu tên', '15000'), ('Túi áo', '10000')]) {
      await tap('Thêm yêu cầu');
      await enter('Yêu cầu', x.$1);
      await enter('Thu thêm', x.$2);
    }
    expect(
      t.getSize(find.widgetWithText(TextField, 'Thu thêm').last).width,
      greaterThan(120),
    );
    await tap('Lưu bảng phụ thu');
    final saved =
        api.calls.where((c) => c.$2 != null).single.$2!['config'] as Map;
    expect(saved['base_fee'], 35000);
    expect(saved['rates'], {
      'chest': {'threshold': 805, 'step': 15, 'amount': 5000},
    });
    expect((saved['options'] as Map).values.toList(), [
      {'label': 'Thêu tên', 'amount': 15000},
      {'label': 'Túi áo', 'amount': 10000},
    ]);
  });

  testWidgets('Điều chỉnh kho trừ phần giữ và xem trước số còn bán', (t) async {
    await _wide(t);
    final api = _FakeApi(
      (path, body) => body != null
          ? {'ok': true, 'id': body['id']}
          : {
              'rows': [
                {
                  'id': 'v1',
                  'sku': 'AS',
                  'size': 'M',
                  'color': 'Trắng',
                  'name': 'Sơ mi',
                  'device_quantity': 3,
                  'reserved_quantity': 2,
                  'store_quantity': 7,
                },
              ],
            },
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebStockPage(api: api, canWrite: true)),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Điều chỉnh kho'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('size-v1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Quầy từ 3 thành 4'), findsOneWidget);
    await t.tap(find.text('Giảm kho'));
    await t.pumpAndSettle();
    expect(find.textContaining('Quầy từ 3 thành 2'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Số lượng'), '2');
    await t.enterText(
      find.widgetWithText(TextField, 'Lý do / ghi chú'),
      'Kiểm kê',
    );
    await t.tap(find.text('Xác nhận điều chỉnh'));
    await t.pumpAndSettle();
    expect(find.textContaining('Không thể giảm quá'), findsOneWidget);
    expect(api.calls.where((c) => c.$2 != null), isEmpty);
    await t.enterText(find.widgetWithText(TextField, 'Số lượng'), '1');
    await t.tap(find.text('Xác nhận điều chỉnh'));
    await t.pumpAndSettle();
    expect(api.calls.where((c) => c.$2 != null).single.$2?['lines'], [
      {'variant_id': 'v1', 'quantity': -1},
    ]);
  });
  testWidgets(
    'Nhập nhiều size đã hết trong cùng một phiếu, cột tình trạng vừa màn hình',
    (t) async {
      await _wide(t);
      t.view.physicalSize = const Size(1015, 900);
      var sends = 0;
      final api = _FakeApi(
        (path, body) => body != null
            ? (++sends == 1
                  ? throw TimeoutException('QA')
                  : {'ok': true, 'id': body['id'], 'repeated': true})
            : {
                'rows': [
                  for (final size in ['S', 'M'])
                    {
                      'id': size,
                      'sku': 'AS-NAM-$size',
                      'size': size,
                      'name': 'Áo sơ mi trắng học sinh nam',
                      'color': 'Trắng',
                      'product_id': 'p',
                      'device_quantity': 0,
                      'reserved_quantity': 0,
                      'store_quantity': 0,
                    },
                ],
              },
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebStockPage(api: api, canWrite: true)),
        ),
      );
      await t.pumpAndSettle();
      expect(t.getRect(find.text('Tình trạng')).right, lessThan(1015));
      await t.tap(find.text('Nhập hàng'));
      await t.pumpAndSettle();
      for (final size in ['S', 'M']) {
        await t.tap(find.byKey(ValueKey('size-$size')));
        await t.pumpAndSettle();
      }
      await t.enterText(find.widgetWithText(TextField, 'Số lượng').last, '5');
      await t.tap(find.text('Xác nhận nhập hàng'));
      await t.pumpAndSettle();
      expect(api.calls.where((c) => c.$2 != null).single.$2?['lines'], [
        {'variant_id': 'S', 'quantity': 1},
        {'variant_id': 'M', 'quantity': 5},
      ]);
      expect(find.textContaining('Chưa xác nhận được phiếu'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Đóng'));
      await t.pumpAndSettle();
      expect(find.text('Vẫn đóng'), findsOneWidget);
      await t.tap(find.text('Quay lại'));
      await t.pumpAndSettle();
      await t.tap(find.text('Thử lại cùng phiếu'));
      await t.pumpAndSettle();
      final posts = api.calls.where((c) => c.$2 != null).toList();
      expect(posts, hasLength(2));
      expect(posts.first.$2, equals(posts.last.$2));
      expect(find.text('Thử lại cùng phiếu'), findsNothing);
    },
  );

  testWidgets('Phiếu gửi hiển thị số thiếu theo size và lý do', (t) async {
    await _wide(t);
    final api = _FakeApi(
      (path, body) => {
        'outgoing': [
          {
            'code': 'CK-CN01-WEB-20261215-001',
            'metadata_json':
                '{"target_store_code":"CN02","target_device_code":"B"}',
            'items_json': '[{"name":"Áo","size":"M","color":"Trắng","variant_id":"v1","quantity":3}]',
            'received_counts': '[{"variant_id":"v1","quantity":2}]',
            'receiver_name': 'Lan',
            'receipt_reason': 'Rách bao',
          },
        ],
      },
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebTransfersPage(api: api)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('M/Trắng · Nhận 2/3 (thiếu 1)'), findsOneWidget);
    expect(find.textContaining('Lan · Rách bao'), findsOneWidget);
  });
  testWidgets(
    'Đơn may cộng hai tùy chọn và làm tròn bậc phụ thu theo từng sản phẩm',
    (t) async {
      await _wide(t);
      final api = _FakeApi(
        (path, body) => {
          'rows': path.contains('rules')
              ? [
                  {
                    'id': 'rule',
                    'name': 'May QA',
                    'config': {
                      'base_fee': 35000,
                      'rates': {
                        'chest': {'threshold': 805, 'step': 15, 'amount': 5000},
                      },
                      'options': {
                        'logo': {'label': 'Thêu tên', 'amount': 15000},
                        'pocket': {'label': 'Túi áo', 'amount': 10000},
                      },
                    },
                  },
                ]
              : path.startsWith('/web/sell/products')
              ? [
                  {
                    'id': 'v',
                    'name': 'Mẫu áo',
                    'size': 'M',
                    'color': 'Trắng',
                    'sku': 'QA-M',
                    'price': 125000,
                    'device_quantity': 10,
                  },
                ]
              : [],
        },
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WebTailoringPage(
              api: api,
              canSell: true,
              canCollect: true,
              canCancel: true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await tap(find.text('Nhận đơn may'));
      await tap(find.byKey(const ValueKey('size-v')));
      expect(find.textContaining('Mẫu áo · M/Trắng'), findsOneWidget);
      final chest = find.widgetWithText(TextField, 'Ngực (cm)');
      await t.ensureVisible(chest);
      await t.enterText(chest, '82,1');
      await t.pumpAndSettle();
      await tap(find.textContaining('Thêu tên (+'));
      await tap(find.textContaining('Túi áo (+'));
      expect(find.textContaining('phụ thu 70.000 đ'), findsOneWidget);
      await tap(find.byIcon(Icons.add_circle_outline));
      expect(find.text('390.000 đ'), findsWidgets);
      await tap(find.textContaining('Thêu tên (+'));
      expect(find.text('360.000 đ'), findsWidgets);
      expect(api.calls.where((c) => c.$2 != null), isEmpty);
    },
  );

  testWidgets('May riêng báo tiền trả lại và khóa chuyển khoản dư', (t) async {
    await _wide(t);
    final api = _FakeApi(
      (path, body) => {
        'rows': path.contains('rules')
            ? [
                {
                  'id': 'rule',
                  'name': 'May',
                  'config': {'base_fee': 0, 'rates': {}, 'options': {}},
                },
              ]
            : [],
      },
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebTailoringPage(
            api: api,
            canSell: true,
            canCollect: true,
            canCancel: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Nhận đơn may'));
    await t.pumpAndSettle();
    final paid = find.widgetWithText(TextField, 'Tiền cọc / đã thu');
    await t.ensureVisible(paid);
    await t.enterText(paid, '50000');
    await t.pumpAndSettle();
    expect(find.text('Tiền trả lại khách'), findsOneWidget);
    await t.ensureVisible(find.text('Tiền mặt'));
    await t.tap(find.text('Tiền mặt'));
    await t.pumpAndSettle();
    await t.tap(find.text('Chuyển khoản').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Tiền chuyển khoản vượt'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Xác nhận đơn may'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('Dòng danh sách trên điện thoại canh trái và bấm được cả dòng', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 800);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final name in ['Lan', 'Nguyễn Thị Hồng Nhung'])
                OperationRow(
                  title: Text(name),
                  subtitle: const Text('0977000111'),
                  trailing: const Text('0 đ'),
                  onTap: () => taps++,
                ),
            ],
          ),
        ),
      ),
    );
    expect(t.getTopLeft(find.text('Lan')).dx, 16);
    expect(t.getTopLeft(find.text('Nguyễn Thị Hồng Nhung')).dx, 16);
    await t.tapAt(Offset(380, t.getCenter(find.text('Lan')).dy));
    expect(taps, 1);
  });

  test('Số ngắn giữ loại, ngày, quầy và không làm mất mã cũ', () {
    for (final e in {
      'HD': 'Hóa đơn',
      'DT': 'Phiếu đổi trả',
      'MR': 'Đơn may',
      'DH': 'Phiếu giữ hàng',
      'CK': 'Chuyển kho',
    }.entries) {
      final ref = DocumentRef('${e.key}-CN01-A2-20261215-007');
      expect(ref.title, '${e.value} #007');
      expect(ref.context, '15/12/2026 · CN01 · Quầy A2');
      expect(ref.matchesNumber('#7'), isTrue);
      expect(ref.matchesNumber('${e.key}007'), isTrue);
      expect(ref.matchesNumber('${e.key}008'), isFalse);
    }
    expect(DocumentRef.isNumberQuery('007'), isTrue);
    expect(DocumentRef.isNumberQuery('#1007'), isTrue);
    expect(DocumentRef.isNumberQuery('0987654321'), isFalse);
    expect(
      DocumentRef('DH-CN01-A2-20261215-007').matchesNumber('HD007'),
      isFalse,
    );
    expect(DocumentRef('HD-CN02-WEB-20261215-1001').title, 'Hóa đơn #1001');
    for (final code in [
      'HD-01',
      'HD-CN01-WEB-20260230-001',
      'KH-CN01-A2-20261215-007',
    ]) {
      expect(DocumentRef(code).summary, code);
    }
  });
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Hóa đơn và đổi trả trùng số trên màn $width px', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      const sale = {
        'id': 'a',
        'code': 'HD-CN01-A2-20261215-007',
        'type': 'HD',
        'issued_at': '2026-12-15T03:00:00Z',
        'total': 125000,
        'paid': 25000,
        'outstanding': 0,
      };
      const exchange = {
        'id': 'b',
        'code': 'DT-CN01-WEB-20261215-007',
        'type': 'DT',
        'kind': 'exchange',
        'issued_at': '2026-12-15T05:00:00Z',
        'total': 0,
        'metadata_json': '{"original_code":"HD-CN01-A2-20261215-007","returned_value":125000,"replacement_value":125000,"cash_due":0}',
      };
      final api = _FakeApi((path, body) {
        final params = Uri.parse(path).queryParameters;
        if (params.containsKey('id')) {
          expect(params['id'], 'b');
          return {
            'document': exchange,
            'returned_lines': [
              {
                'name': 'Áo cũ',
                'size': 'M',
                'color': 'Trắng',
                'quantity': 1,
                'credit': 125000,
              },
            ],
            'lines': [
              {
                'name': 'Áo mới',
                'size': 'L',
                'color': 'Trắng',
                'unit_price': 125000,
                'quantity': 1,
              },
            ],
          };
        }
        return {
          'rows': [sale, exchange],
        };
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WebInvoicesPage(
              api: api,
              canCollect: false,
              canReturn: true,
              canVoid: true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '#007');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(Uri.parse(api.calls.last.$1).queryParameters['search'], '#007');
      expect(find.textContaining('Hóa đơn #007'), findsOneWidget);
      expect(find.textContaining('Quầy A2'), findsOneWidget);
      expect(find.textContaining('Quầy Web'), findsOneWidget);
      expect(find.textContaining('Nợ 100.000'), findsNothing);
      final row = find.textContaining('Phiếu đổi trả #007');
      await t.ensureVisible(row);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text('DT-CN01-WEB-20261215-007'), findsOneWidget);
      expect(find.byTooltip('Sao chép mã đầy đủ'), findsOneWidget);
      expect(find.textContaining('Áo cũ'), findsOneWidget);
      expect(find.textContaining('Áo mới'), findsOneWidget);
      expect(find.text('Chênh lệch'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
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
      await tester.tap(find.byKey(const ValueKey('size-v1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thêm 1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('200.000'), findsWidgets);
      await tester.tap(find.text('Ưu đãi'));
      await tester.pumpAndSettle();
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
      expect(find.text('Hóa đơn #001'), findsOneWidget);
      expect(find.text('HD-CN01-WEB-20261206-001'), findsOneWidget);
      expect(find.textContaining('10.000'), findsWidgets);
      await tester.tap(find.text('Bán đơn mới'));
      await tester.pumpAndSettle();
      expect(
        find.text('Bấm vào size để thêm sản phẩm vào giỏ.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Thu nợ 320 px giữ nguyên khoản thu khi mất phản hồi và không đoán số dư',
    (t) async {
      t.view.physicalSize = const Size(320, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final lost = Completer<Map<String, Object?>>();
      final posts = <Map<String, Object?>>[];
      final api = _FakeApi((path, body) {
        if (body == null) {
          return {
            'rows': [
              for (final i in [1, 2])
                {
                  'id': 'd$i',
                  'code': 'HD-CN01-WEB-20261215-00$i',
                  'issued_at': '2026-12-15T08:30:00Z',
                  'total': 200000,
                  'outstanding': 200000,
                },
            ],
          };
        }
        posts.add(body);
        if (posts.length == 1) return lost.future;
        if (posts.length == 2) return {'ok': true, 'repeated': true};
        return {...body, 'ok': true, 'repeated': true, 'remaining': 150000};
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCollectDialog(
                  context,
                  OpsClient(api),
                  'c1',
                  'Khách QA',
                ),
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Mở'));
      await t.pumpAndSettle();
      // Khách nợ hai hóa đơn thì chọn sẵn thu gộp; ở đây thu riêng một hóa đơn.
      expect(find.textContaining('Thu gộp · còn nợ 400.000'), findsOneWidget);
      await t.tap(find.textContaining('Hóa đơn #001 · còn nợ'));
      await t.pumpAndSettle();
      final input = find.widgetWithText(TextField, 'Số tiền thu');
      await t.enterText(input, '200001');
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Thu tiền'))
            .onPressed,
        isNull,
      );
      expect(find.textContaining('vượt mức'), findsOneWidget);
      await t.enterText(input, '50000');
      await t.pumpAndSettle();
      expect(find.text('150.000 đ'), findsOneWidget);
      final pay = find.text('Thu tiền');
      await t.tap(pay);
      await t.tap(pay);
      await t.pump();
      expect(posts, hasLength(1));
      expect(t.widget<TextField>(input).enabled, isFalse);
      lost.completeError(TimeoutException('QA'));
      await t.pumpAndSettle();
      final retry = find.text('Thử lại cùng khoản thu');
      expect(retry, findsOneWidget);
      expect(find.textContaining('Không thu lại'), findsOneWidget);
      expect(t.widget<TextField>(input).enabled, isFalse);
      await t.tap(retry);
      await t.pumpAndSettle();
      expect(find.textContaining('Đã thu 50.000'), findsNothing);
      await t.tap(retry);
      await t.pumpAndSettle();
      expect(posts, hasLength(3));
      expect(posts.last, equals(posts.first));
      expect(posts.last['amount'], 50000);
      expect(posts.last['document_id'], 'd1');
      expect(find.textContaining('Còn nợ 150.000'), findsOneWidget);
      expect(find.text('Thu tiền'), findsNothing);
      expect(retry, findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Thu nợ tải lỗi thì thử lại được ngay trong hộp thoại', (
    t,
  ) async {
    await _wide(t);
    var tries = 0;
    final api = _FakeApi((path, body) {
      if (++tries == 1) throw TimeoutException('QA');
      return {
        'rows': [
          {'id': 'd1', 'code': 'HD-QA', 'total': 5000, 'outstanding': 5000},
        ],
      };
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showCollectDialog(context, OpsClient(api), 'c1', 'Khách QA'),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Mở'));
    await t.pumpAndSettle();
    expect(find.text('Thu tiền'), findsNothing);
    await t.tap(find.text('Thử lại'));
    await t.pumpAndSettle();
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text('Thu tiền'), findsOneWidget);
    expect(tries, 2);
  });

  testWidgets('Tìm nợ toàn cửa hàng và bỏ qua phản hồi đến muộn', (t) async {
    await _wide(t);
    final slow = Completer<Map<String, Object?>>();
    final api = _FakeApi((path, body) {
      final params = Uri.parse(path).queryParameters;
      if (params['search'] == 'anh') return slow.future;
      return {
        'rows': [
          {
            'id': 'c',
            'name': params['late'] == '1'
                ? 'Nợ quá hạn'
                : params['search'] ?? 'Ban đầu',
            'debt': 23000,
          },
        ],
      };
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WebDebtsPage(api: api)),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'anh');
    await t.pump(const Duration(milliseconds: 350));
    await t.enterText(find.byType(TextField), '0988');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    slow.complete({'rows': []});
    await t.pumpAndSettle();
    expect(find.text('0988'), findsWidgets);
    expect(find.text('23.000 đ'), findsWidgets);
    await t.tap(find.text('Khách có nợ quá hạn'));
    await t.pumpAndSettle();
    expect(find.text('Nợ quá hạn'), findsOneWidget);
    expect(Uri.parse(api.calls.last.$1).queryParameters, {
      'search': '0988',
      'late': '1',
    });
  });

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
          return {...body, 'ok': true, 'remaining': 150000};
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
        'document': {
          'id': 'hd1',
          'code': 'HD-01',
          'type': 'HD',
          'customer_id': 'c1',
        },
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
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Xác nhận đổi trả'),
          )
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
            'id': 'hd1',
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
      return {
        'document_id': body['id'],
        'code': 'DT-01',
        'settlement': body['expected_settlement'],
      };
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
    final save = find.widgetWithText(FilledButton, 'Xác nhận đổi trả');
    final field = find.widgetWithText(TextField, 'Khách trả thêm');
    await t.enterText(
      find.widgetWithText(TextField, 'Lý do đổi/trả (bắt buộc)'),
      'Đổi áo',
    );
    await t.ensureVisible(field);
    expect(t.widget<TextField>(field).controller!.text, '50.000');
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

  testWidgets(
    'Đổi trả Web: chỉ xác nhận khi số hoàn khớp, thử lại cùng phiếu',
    (tester) async {
      await _wide(tester);
      final sent = <Map<String, Object?>>[];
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
          sent.add(body);
          return {
            'document_id': body['id'],
            'code': 'DT-001',
            'settlement': {
              ...body['expected_settlement'] as Map,
              if (sent.length == 1) 'refund': 99999,
            },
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
                  builder: (_) => ReturnFlowDialog(
                    client: OpsClient(api),
                    documentId: 'hd1',
                  ),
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
      await tester.tap(find.widgetWithText(FilledButton, 'Xác nhận đổi trả'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Xác nhận đổi trả').last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thử lại cùng phiếu'));
      await tester.pumpAndSettle();
      expect(sent, hasLength(2));
      expect(sent.first, equals(sent.last));
      expect(find.text('Thử lại cùng phiếu'), findsNothing);
      final saved = api.calls
          .lastWhere((c) => c.$2?['quote'] != true && c.$2 != null)
          .$2!;
      expect(saved['items'], [
        {'line_id': 'l1', 'quantity': 1},
      ]);
      expect(saved['reason'], 'Khách đổi ý');
      expect(saved['void_original'], false);
      expect(saved['expected_cash_due'], 0);
    },
  );
}
