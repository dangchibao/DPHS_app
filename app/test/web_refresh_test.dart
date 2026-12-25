import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_attendance_page.dart';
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

void main() {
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
