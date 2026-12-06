import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/money.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class WebPayrollPage extends StatefulWidget {
  const WebPayrollPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebPayrollPage> createState() => _WebPayrollPageState();
}

class _WebPayrollPageState extends State<WebPayrollPage> {
  final month = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 7),
  );
  List<Map<String, dynamic>> employees = [], rows = [];
  Map<String, Object?>? quote;
  String? employee, error;
  String rosterCursor = '', historyCursor = '';
  String? historyEmployee, historyMonth;
  bool busy = false, moreEmployees = false, moreHistory = false;
  @override
  void initState() {
    super.initState();
    roster();
  }

  @override
  void dispose() {
    month.dispose();
    super.dispose();
  }

  Future<void> roster({bool next = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final data = await widget.api.send(
        '/web/payroll${next ? '?cursor=${Uri.encodeComponent(rosterCursor)}' : ''}',
      );
      if (mounted) {
        setState(() {
          employees = (data['employees'] as List).cast<Map<String, dynamic>>();
          rosterCursor = data['cursor'] as String;
          moreEmployees = data['has_more'] == true;
          employee = employees.firstOrNull?['id'] as String?;
          rows = [];
          quote = null;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load({bool preview = false, bool next = false}) async {
    if (busy || employee == null) return;
    final requestedEmployee = employee!, requestedMonth = month.text.trim();
    if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(requestedMonth)) {
      setState(() => error = 'Nhập kỳ lương dạng năm-tháng, ví dụ 2026-11.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      quote = null;
      if (!next) rows = [];
    });
    try {
      final query = Uri(
        queryParameters: {
          'employee_id': requestedEmployee,
          'month': requestedMonth,
          if (!preview &&
              next &&
              requestedEmployee == historyEmployee &&
              requestedMonth == historyMonth)
            'cursor': historyCursor,
        },
      ).query;
      final data = await widget.api.send(
        '${preview ? '/payroll/preview' : '/web/payroll'}?$query',
      );
      if (mounted) {
        setState(() {
          if (preview) {
            quote = data;
          } else {
            rows = (data['rows'] as List).cast<Map<String, dynamic>>();
            historyCursor = data['cursor'] as String;
            moreHistory = data['has_more'] == true;
            historyEmployee = requestedEmployee;
            historyMonth = requestedMonth;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String money(Object? value) => formatWholeVnd(BigInt.parse(value.toString()));
  Widget totals(Map totals) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final entry in [
        ('base_pay', 'Lương theo công'),
        ('commission_pay', 'Hoa hồng'),
        ('bonus_pay', 'Thưởng'),
        ('total_pay', 'Tổng lương'),
      ])
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: entry.$1 == 'total_pay'
                ? AppColors.primarySoft
                : const Color(0xfff1f5f9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${entry.$2}: ${money(totals[entry.$1] ?? 0)}',
            style: TextStyle(
              fontWeight: entry.$1 == 'total_pay'
                  ? FontWeight.w700
                  : FontWeight.w500,
            ),
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const PageHeader(
        title: 'Lương',
        subtitle: 'Xem lương đã chốt và dự tính theo từng nhân viên. Chỉ chủ và kế toán xem được.',
      ),
      SectionCard(
        child: Wrap(
          spacing: Gap.md,
          runSpacing: Gap.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: DropdownButtonFormField<String>(
                key: ValueKey(rosterCursor),
                initialValue: employee,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Nhân viên'),
                items: [
                  for (final e in employees)
                    DropdownMenuItem(
                      value: e['id'] as String,
                      child: Text(
                        '${e['display_name']}${e['active'] == 0 ? ' · Ngừng làm' : ''}',
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        employee = v;
                        rows = [];
                        quote = null;
                        moreHistory = false;
                      }),
              ),
            ),
            SizedBox(
              width: 170,
              child: TextField(
                controller: month,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'Kỳ lương',
                  hintText: '2026-11',
                  helperText: 'Năm-tháng',
                ),
              ),
            ),
            FilledButton(
              onPressed: busy ? null : () => load(),
              child: const Text('Xem kỳ lương'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => load(preview: true),
              child: const Text('Dự tính hiện tại'),
            ),
            if (moreEmployees)
              OutlinedButton(
                onPressed: busy ? null : () => roster(next: true),
                child: const Text('Nhóm nhân viên tiếp'),
              ),
          ],
        ),
      ),
      const SizedBox(height: Gap.md),
      BusyBar(busy),
      if (error != null) ...[
        InlineMessage(error!, tone: Tone.danger),
        const SizedBox(height: Gap.md),
      ],
      if (quote != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.md),
          child: SectionCard(
            title: 'Dự tính · chưa phải phiếu lương',
            trailing: const StatusPill('Tạm tính', tone: Tone.warning),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${quote!['employee_name']} · ${quote!['period_start']} đến ${quote!['period_end']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: Gap.sm),
                totals(quote!['totals'] as Map),
                const SizedBox(height: Gap.sm),
                const Text(
                  'Chỉ gồm dữ liệu đã đồng bộ. Cần hoàn tất kỳ và đối soát mọi máy trước khi chốt.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.md),
          child: SectionCard(
            title: '${r['employee_name']} · ${r['period_start']}',
            trailing: r['void_reason'] != null
                ? const StatusPill('Đã hủy', tone: Tone.danger)
                : r['needs_reconcile'] == 1
                ? const StatusPill('Cần đối soát lại', tone: Tone.warning)
                : const StatusPill('Đã chốt', tone: Tone.success),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r['void_reason'] != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.sm),
                    child: Text('Lý do hủy: ${r['void_reason']}'),
                  ),
                totals(jsonDecode(r['totals_json'] as String) as Map),
                const SizedBox(height: Gap.sm),
                Text(
                  'Chốt lúc ${formatDateTime(r['created_at'])}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      if (!busy && error == null && quote == null && rows.isEmpty)
        const EmptyState(
          icon: Icons.payments_outlined,
          title: 'Chọn nhân viên và kỳ lương',
          message: 'Bấm Xem kỳ lương để mở phiếu đã chốt, hoặc Dự tính hiện tại để xem tạm tính.',
        ),
      if (moreHistory)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: busy ? null : () => load(next: true),
            child: const Text('Lịch sử tiếp'),
          ),
        ),
      const SizedBox(height: Gap.md),
      const Text(
        'Cấu hình, chốt, hủy và in phiếu lương thực hiện trên ứng dụng cài đặt (Windows/Android) sau khi đối soát các máy.',
        style: TextStyle(color: AppColors.muted, fontSize: 13),
      ),
    ],
  );
}
