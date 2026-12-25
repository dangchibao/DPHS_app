import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/reports/report_service.dart';
import 'package:ngoc_thanh_pos/features/web/web_attendance_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_backup_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_data.dart';
import 'package:ngoc_thanh_pos/features/web/web_pages.dart';
import 'package:ngoc_thanh_pos/features/web/web_payroll_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_payroll_rule_dialog.dart';
import 'package:ngoc_thanh_pos/features/web/web_schools_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_bank_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_combos_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_ops_widgets.dart';
import 'package:ngoc_thanh_pos/features/web/web_pricing_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_sizes_page.dart';
import 'package:ngoc_thanh_pos/features/web/web_tailoring_rules_page.dart';

typedef _Data = Map<String, Object?>;

class _Api extends CloudApi {
  _Api(this.handle) : super('https://fixture.test');
  final FutureOr<_Data> Function(Uri url, _Data? body) handle;
  @override
  Future<_Data> send(
    String path, {
    _Data? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async => handle(Uri.parse(path), body);
}

Future<void> _show(WidgetTester t, Widget child, {double width = 1150}) async {
  t.view.physicalSize = Size(width, 920);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await t.pumpAndSettle();
}

const _employees = [
  {'id': 'qa', 'display_name': 'Nhân viên QA', 'active': 1},
];
const _bank = {
  'configured': true,
  'account_number': '000123',
  'account_holder': 'NGUOI NHAN QA',
  'bank_name': 'Ngân hàng QA',
  'qr_png': '',
};

Future<void> _tap(WidgetTester t, String text) async {
  final item = find.text(text).last;
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

const _stats = {
  'counts': {
    'documents': 67,
    'customers': 39,
    'payments': 4,
    'stock': 21,
    'audit': 100,
    'devices': 2,
  },
  'datasets': [
    {'key': 'customers', 'title': 'Khách hàng và công nợ'},
  ],
  'schema_version': 30,
};

class _Hub extends WebDataHub {
  _Hub(super.api);
  void reload(bool state) {
    loading = state;
    notifyListeners();
  }
}

void main() {
  testWidgets('Sao lưu lỗi không hiện số 0 giả hay xuất số liệu cũ ở 320 px', (
    t,
  ) async {
    int times = 0;
    final api = _Api((url, body) {
      if (++times == 2) throw TimeoutException('QA');
      return _stats;
    });
    addTearDown(api.close);
    await _show(t, WebBackupPage(api: api), width: 320);
    expect(find.text('67'), findsOneWidget);
    await t.tap(find.byTooltip('Tải lại'));
    await t.pumpAndSettle();
    expect(find.text('67'), findsNothing);
    expect(find.text('0'), findsNothing);
    expect(find.text('Tải Excel'), findsNothing);
    expect(find.textContaining('Chưa tải được số liệu'), findsOneWidget);
    await t.tap(find.byTooltip('Tải lại'));
    await t.pumpAndSettle();
    expect(find.text('67'), findsOneWidget);
  });

  testWidgets(
    'Mở lại XLSX kiểm tra số điện thoại, công nợ, chữ và cảnh báo thiếu dòng',
    (t) async {
      final api = _Api(
        (url, body) => body == null
            ? _stats
            : {
                'dataset': body['dataset'],
                'truncated': true,
                'rows': [
                  {'name': '=Tên QA', 'phone': '001234', 'debt': 125000},
                ],
              },
      );
      addTearDown(api.close);
      Uint8List? bytes;
      await _show(
        t,
        WebBackupPage(
          api: api,
          saveFile: (name, output) async {
            expect(name, endsWith('chưa đủ.xlsx'));
            bytes = output;
          },
        ),
      );
      await _tap(t, 'Tải Excel');
      final archive = ZipDecoder().decodeBytes(bytes!);
      final xml = utf8.decode(
        archive.findFile('xl/worksheets/sheet1.xml')!.content,
      );
      expect(xml, contains('001234'));
      expect(xml, contains('125000'));
      expect(xml, contains('=Tên QA'));
      expect(xml, isNot(contains('<f>')));
      expect(find.textContaining('Vẫn còn dữ liệu chưa xuất'), findsOneWidget);
    },
  );

  testWidgets('Rời trang khi chờ bản xuất không tự tải tệp của phiên cũ', (
    t,
  ) async {
    final reply = Completer<_Data>();
    final api = _Api((url, body) => body == null ? _stats : reply.future);
    addTearDown(api.close);
    var saved = false;
    await _show(
      t,
      WebBackupPage(
        api: api,
        saveFile: (name, output) async {
          saved = true;
        },
      ),
    );
    await t.tap(find.text('Tải Excel'));
    await t.pump();
    await t.pumpWidget(const SizedBox.shrink());
    reply.complete({
      'dataset': 'customers',
      'truncated': false,
      'rows': [
        {'name': 'QA'},
      ],
    });
    await t.pumpAndSettle();
    expect(saved, isFalse);
  });

  testWidgets(
    'Danh sách báo cáo ở 320 px giữ từ khóa khi tải lại, tìm không dấu và dấu tổ hợp',
    (t) async {
      final api = _Api((url, body) => {});
      addTearDown(api.close);
      final hub = _Hub(api)..loadedAt = DateTime.now();
      addTearDown(hub.dispose);
      hub.data = ReportData(
        hub.range,
        {},
        {
          'qa': const ReportTable(
            ['Tên'],
            [
              ['Đặng Thu Hương'],
              ['Đa\u0323\u0306ng Thu Hương'],
              ['Lê Bình'],
            ],
          ),
        },
        '2026-12-25',
        storeLabel: 'QA',
      );
      await _show(
        t,
        ReportListPage(
          hub: hub,
          title: 'Khách hàng',
          subtitle: 'QA',
          table: 'qa',
          columns: const [0],
          searchColumns: const {0},
          emptyText: 'Trống',
        ),
        width: 320,
      );
      final field = find.byType(TextField);
      expect(t.getSize(field).width, lessThanOrEqualTo(320));
      await t.enterText(field, 'dang thu');
      await t.pumpAndSettle();
      expect(find.text('Lê Bình'), findsNothing);
      expect(find.text('Đặng Thu Hương'), findsOneWidget);
      expect(find.text('Đa\u0323\u0306ng Thu Hương'), findsOneWidget);
      hub.reload(true);
      await t.pump();
      hub.reload(false);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(field).controller!.text, 'dang thu');
      await t.enterText(field, '');
      await t.pumpAndSettle();
      expect(find.text('Lê Bình'), findsOneWidget);
    },
  );

  testWidgets(
    'Sửa học sinh lớp cũ đã ngừng, chọn lớp mới, thử lại giữ đúng mã',
    (t) async {
      final saved = <_Data>[];
      final api = _Api((url, body) {
        if (body != null) {
          saved.add(body);
          if (saved.length == 1) throw TimeoutException('QA');
          return {
            'ok': true,
            'id': body['student_id'],
            'request_id': body['id'],
          };
        }
        if (url.queryParameters.containsKey('student_id')) return {'rows': []};
        return {
          'schools': [
            {'id': 's1', 'name': 'Trường A', 'active': 1},
            {'id': 's2', 'name': 'Trường B', 'active': 0},
          ],
          'classes': [
            {
              'id': 'c1',
              'name': '1A',
              'school_id': 's1',
              'school_name': 'Trường A',
              'academic_year': '2026',
              'active': 0,
            },
            {
              'id': 'c2',
              'name': '1B',
              'school_id': 's1',
              'school_name': 'Trường A',
              'academic_year': '2026',
              'active': 1,
            },
            {
              'id': 'c3',
              'name': '1C',
              'school_id': 's2',
              'school_name': 'Trường B',
              'academic_year': '2026',
              'active': 1,
            },
          ],
          'students': [
            {
              'id': 'a',
              'name': 'An QA',
              'student_code': 'HS001',
              'class_id': 'c1',
              'class_name': '1A',
              'school_name': 'Trường A',
              'parent_name': 'Phụ huynh QA',
              'active': 1,
            },
          ],
        };
      });
      addTearDown(api.close);
      await _show(t, WebSchoolsPage(api: api, canEdit: true), width: 320);
      await t.scrollUntilVisible(
        find.text('HS001'),
        380,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(t, 'HS001');
      await _tap(t, 'Sửa thông tin');
      expect(
        find.textContaining('Lớp cũ hoặc trường đã ngừng'),
        findsOneWidget,
      );
      await _tap(t, 'Lưu học sinh');
      expect(saved, isEmpty);
      await _tap(t, 'Lớp');
      expect(find.text('1C · Trường B · 2026'), findsNothing);
      await _tap(t, '1B · Trường A · 2026');
      await _tap(t, 'Lưu học sinh');
      expect(saved.single['class_id'], 'c2');
      await _tap(t, 'Thử lưu lại');
      expect(saved.last, saved.first);
      expect(saved.length, 2);
      expect(find.text('Đã lưu học sinh.'), findsOneWidget);
    },
  );

  testWidgets(
    'Lỗi danh sách lương có thể thử lại, tải thêm giữ nhân viên cũ và bỏ lịch sử cũ',
    (t) async {
      var count = 0;
      final api = _Api((url, body) {
        if (++count == 1) throw TimeoutException('QA');
        if (url.queryParameters.containsKey('employee_id')) {
          return {'rows': [], 'cursor': 'row', 'has_more': true};
        }
        if (url.queryParameters.containsKey('cursor')) {
          return {
            'employees': [
              {'id': 'qb', 'display_name': 'Nhân viên QB', 'active': 1},
            ],
            'cursor': 'qb',
            'has_more': false,
          };
        }
        return {'employees': _employees, 'cursor': 'qa', 'has_more': true};
      });
      addTearDown(api.close);
      await _show(t, WebPayrollPage(api: api), width: 320);
      await _tap(t, 'Thử lại');
      await _tap(t, 'Xem kỳ lương');
      expect(find.text('Lịch sử tiếp'), findsOneWidget);
      await _tap(t, 'Nhóm nhân viên tiếp');
      expect(find.text('Lịch sử tiếp'), findsNothing);
      expect(find.text('Nhân viên QA'), findsOneWidget);
      await _tap(t, 'Nhân viên QA');
      expect(find.text('Nhân viên QB'), findsOneWidget);
    },
  );

  for (final cancel in [false, true]) {
    testWidgets(
      'Lương ${cancel ? "hủy chốt" : "chốt"} sau mất phản hồi giữ đúng mã và nội dung',
      (t) async {
        final saved = <_Data>[];
        final api = _Api((url, body) {
          if (body != null) {
            saved.add(body);
            if (saved.length == 1) return {'ok': true, 'id': 'wrong'};
            return {'ok': true, 'id': body['id']};
          }
          if (url.path == '/payroll/preview') {
            return {
              'employee_id': 'qa',
              'employee_name': 'Nhân viên QA',
              'quote_hash': 'qa-quote',
              'period_start': '2026-11-01',
              'period_complete': true,
              'devices': [],
              'totals': {'total_pay': 125000},
            };
          }
          if (url.queryParameters.containsKey('employee_id')) {
            return {
              'rows': [
                if (cancel && saved.isEmpty)
                  {
                    'id': 'r1',
                    'employee_name': 'Nhân viên QA',
                    'period_start': '2026-11-01',
                    'created_at': '2026-12-10',
                    'totals_json': '{"total_pay":125000}',
                  },
              ],
              'cursor': '',
              'has_more': false,
            };
          }
          return {'employees': _employees, 'cursor': 'qa', 'has_more': false};
        });
        addTearDown(api.close);
        await _show(t, WebPayrollPage(api: api));
        await t.enterText(find.byType(TextField), '2026-11');
        if (cancel) {
          await _tap(t, 'Xem kỳ lương');
          await _tap(t, 'Hủy chốt');
          await t.enterText(
            find.widgetWithText(TextField, 'Lý do'),
            'Kiểm tra công',
          );
          await t.pumpAndSettle();
          await _tap(t, 'Hủy chốt');
        } else {
          await _tap(t, 'Dự tính hiện tại');
          await _tap(t, 'Chốt lương kỳ này');
          await _tap(t, 'Chốt lương');
        }
        expect(saved.single['action'], cancel ? 'void' : 'issue');
        await _tap(t, 'Thử lại cùng yêu cầu');
        expect(saved, hasLength(2));
        expect(saved.first, saved.last);
        expect(
          find.text(cancel ? 'Đã hủy chốt kỳ lương.' : 'Đã chốt lương.'),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'Cấu hình lương chặn làm tròn hoa hồng và giữ bản gửi khi mất mạng',
    (t) async {
      final saved = <_Data>[];
      final api = _Api((url, body) {
        saved.add(body!);
        if (saved.length == 1) throw TimeoutException('QA');
        return {'ok': true, 'id': body['id']};
      });
      addTearDown(api.close);
      await _show(
        t,
        PayrollRuleDialog(
          client: OpsClient(api),
          employeeId: 'qa',
          employeeName: 'QA',
          month: '2026-11',
        ),
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Lương cơ bản một tháng'),
        '5200000',
      );
      final commission = find.widgetWithText(
        TextField,
        'Hoa hồng trên doanh số',
      );
      await t.enterText(commission, '5,123');
      await _tap(t, 'Lưu cấu hình');
      expect(saved, isEmpty);
      expect(find.textContaining('tối đa 2 chữ số'), findsOneWidget);
      await t.enterText(commission, '5,12');
      await _tap(t, 'Lưu cấu hình');
      expect((saved.single['config'] as Map)['commission_bps'], 512);
      await _tap(t, 'Thử lưu lại');
      expect(saved, hasLength(2));
      expect(saved.first, saved.last);
    },
  );

  testWidgets(
    'Chấm công không hiển thị bảng, tổng và từ chối tháng cũ khi tháng khác lỗi',
    (t) async {
      var reads = 0;
      final months = <String?>[];
      final api = _Api((url, body) {
        months.add(url.queryParameters['from']);
        if (++reads == 2) throw TimeoutException('QA');
        return {
          'rows': reads == 1
              ? [
                  {
                    'employee_id': 'qa',
                    'display_name': 'Công tháng cũ',
                    'day_units': 2,
                    'work_day': months.first,
                    'reason': 'Đi làm',
                  },
                ]
              : [],
          'employees': _employees,
          'rejections': reads == 1
              ? [
                  {'display_name': 'Từ chối cũ', 'work_day': months.first},
                ]
              : [],
        };
      });
      addTearDown(api.close);
      await _show(t, WebAttendancePage(api: api));
      expect(find.text('Tổng công trong tháng'), findsOneWidget);
      await t.tap(find.byTooltip('Tháng trước'));
      await t.pumpAndSettle();
      expect(find.text('Tổng công trong tháng'), findsNothing);
      expect(find.text('Công tháng cũ'), findsNothing);
      expect(find.textContaining('Từ chối cũ'), findsNothing);
      expect(find.text('Chưa có chấm công trong tháng này'), findsNothing);
      await t.tap(find.text('Thử lại'));
      await t.pumpAndSettle();
      expect(months[1], isNot(months[0]));
      expect(months[2], months[1]);
      expect(find.text('Chưa có chấm công trong tháng này'), findsOneWidget);
    },
  );
  testWidgets(
    'Chấm bù giới hạn ngày trong tháng đang xem, thử lại giữ nguyên nội dung',
    (t) async {
      final sent = <_Data>[];
      late String from, to;
      final api = _Api((url, body) {
        if (body != null) {
          sent.add(body);
          if (sent.length == 1) throw TimeoutException('QA');
          return {'ok': true, 'id': body['id']};
        }
        from = url.queryParameters['from']!;
        to = url.queryParameters['to']!;
        return {'employees': _employees, 'rows': [], 'rejections': []};
      });
      addTearDown(api.close);
      await _show(t, WebAttendancePage(api: api));
      await t.tap(find.byTooltip('Tháng trước'));
      await t.pumpAndSettle();
      await t.tap(find.text('Chấm công').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Nhân viên'));
      await t.pumpAndSettle();
      await t.tap(find.text('Nhân viên QA').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Lưu chấm công'));
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      expect(find.textContaining('Chọn ngày làm việc'), findsOneWidget);
      await t.tap(find.byIcon(Icons.calendar_month_outlined));
      await t.pumpAndSettle();
      final calendar = t.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(calendar.firstDate, DateTime.parse(from));
      expect(
        calendar.lastDate,
        DateTime.parse(to).subtract(const Duration(days: 1)),
      );
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      await t.tap(find.text('Nửa ngày'));
      await t.pumpAndSettle();
      await t.tap(find.text('Lưu chấm công'));
      await t.pumpAndSettle();
      expect(sent.single['day'], from);
      expect(sent.single['units'], 1);
      expect(sent.single['employee_id'], 'qa');
      await t.tap(find.text('Thử lưu lại'));
      await t.pumpAndSettle();
      expect(sent.length, 2);
      expect(sent[0], sent[1]);
      expect(find.text('Đã ghi chấm công.'), findsOneWidget);
    },
  );
  testWidgets(
    'Tài khoản nhận tiền không dùng lại QR cũ khi hiện lại quầy hoặc khi tải lỗi',
    (t) async {
      final data = Completer<_Data>();
      var count = 0;
      final api = _Api((url, body) {
        if (++count == 1) return _bank;
        if (count == 2) return data.future;
        return {..._bank, 'account_number': '000456'};
      });
      addTearDown(api.close);
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      await _show(
        t,
        ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder: (_, state, child) =>
              Visibility(visible: state, maintainState: true, child: child!),
          child: WebTransferAccount(client: OpsClient(api)),
        ),
        width: 320,
      );
      expect(find.textContaining('000123'), findsOneWidget);
      visible.value = false;
      await t.pump();
      visible.value = true;
      await t.pump();
      expect(find.textContaining('000123'), findsNothing);
      expect(count, 2);
      data.completeError(TimeoutException('QA'));
      await t.pumpAndSettle();
      expect(find.textContaining('000123'), findsNothing);
      await t.tap(find.text('Thử lại'));
      await t.pumpAndSettle();
      expect(find.textContaining('000456'), findsOneWidget);
    },
  );
  testWidgets(
    'Lỗi tải cấu hình không mở form trống, sửa sau mất phản hồi gửi mã mới',
    (t) async {
      final sent = <_Data>[];
      int reads = 0;
      final api = _Api((url, body) {
        if (body != null) {
          sent.add(body);
          if (sent.length == 1) throw TimeoutException('QA');
          return {'ok': true, 'id': body['id']};
        }
        if (++reads == 1) throw TimeoutException('QA');
        return _bank;
      });
      addTearDown(api.close);
      await _show(t, WebBankPage(api: api));
      expect(find.text('Lưu tài khoản'), findsNothing);
      await t.tap(find.text('Thử lại'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'Thử QA');
      await t.pumpAndSettle();
      await t.tap(find.text('Lưu tài khoản'));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'Số tài khoản'),
        '000456',
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Lưu tài khoản'));
      await t.pumpAndSettle();
      expect(sent.length, 2);
      expect(sent[0]['id'], isNot(sent[1]['id']));
      expect(find.textContaining('Đã lưu.'), findsOneWidget);
    },
  );
  testWidgets('Đổi số tài khoản chặn lưu với ảnh QR cũ', (t) async {
    final api = _Api(
      (url, body) => {
        ..._bank,
        'qr_png': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAHjtwTQAAAABJRU5ErkJggg==',
      },
    );
    addTearDown(api.close);
    await _show(t, WebBankPage(api: api));
    await t.enterText(find.widgetWithText(TextField, 'Số tài khoản'), '000789');
    await t.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Lưu tài khoản');
    expect(
      find.textContaining('Ngân hàng hoặc số tài khoản đã đổi'),
      findsOneWidget,
    );
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.tap(find.text('Bỏ ảnh QR'));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(save).onPressed, isNotNull);
  });
  for (final page in ['sizes', 'combos', 'prices', 'fees']) {
    testWidgets('Lỗi danh mục $page chặn sửa và có thể thử lại ở 320 px', (
      t,
    ) async {
      var calls = 0;
      final api = _Api((url, body) {
        if (++calls == 1) throw TimeoutException('QA');
        return {'rows': [], 'products': [], 'schools': []};
      });
      addTearDown(api.close);
      await _show(t, switch (page) {
        'sizes' => WebSizesPage(api: api, canEdit: true),
        'combos' => WebCombosPage(api: api, canEdit: true),
        'prices' => WebPricingPage(api: api, canEdit: true),
        _ => WebTailoringRulesPage(api: api, canEdit: true),
      }, width: 320);
      expect(
        t.widget<FilledButton>(find.bySubtype<FilledButton>().first).onPressed,
        isNull,
      );
      expect(find.text('Gợi ý'), findsNothing);
      await t.tap(find.text('Thử lại'));
      await t.pumpAndSettle();
      expect(calls, 2);
      expect(
        t.widget<FilledButton>(find.bySubtype<FilledButton>().first).onPressed,
        isNotNull,
      );
      expect(find.text('Thử lại'), findsNothing);
    });
  }
}
