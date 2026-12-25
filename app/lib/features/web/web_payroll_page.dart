import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/money.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../employees/payroll_slip.dart';
import 'web_ops_widgets.dart';
import 'web_payroll_rule_dialog.dart';
import 'web_slips.dart';

class WebPayrollPage extends StatefulWidget {
  const WebPayrollPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebPayrollPage> createState() => _WebPayrollPageState();
}

class _WebPayrollPageState extends State<WebPayrollPage> {
  final month = TextEditingController(
    text: DateTime.now()
        .toUtc()
        .add(const Duration(hours: 7))
        .toIso8601String()
        .substring(0, 7),
  );
  List<Map<String, dynamic>> employees = [], rows = [];
  Map<String, Object?>? quote;
  String? employee, error;
  String rosterCursor = '', historyCursor = '';
  bool get canLoad => !busy && employee != null;
  bool validPeriod(String value) =>
      RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value) &&
      value.compareTo('2000-01') >= 0 &&
      value.compareTo('9998-12') <= 0;

  void clearHistory() {
    rows = [];
    quote = null;
    moreHistory = false;
    historyCursor = '';
    error = null;
    unissued = '';
  }

  /// Kỳ vừa xem mà chưa có phiếu nào được chốt.
  String unissued = '';
  bool busy = false, moreEmployees = false, moreHistory = false;
  bool sending = false;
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
    setState(() {
      busy = true;
      clearHistory();
    });
    try {
      final data = await widget.api.send(
        '/web/payroll${next ? '?cursor=${Uri.encodeComponent(rosterCursor)}' : ''}',
      );
      if (mounted) {
        setState(() {
          employees = [if (next) ...employees, ...rowsOf(data, 'employees')];
          rosterCursor = data['cursor'] as String;
          moreEmployees = data['has_more'] == true;
          employee ??= employees.firstOrNull?['id'] as String?;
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
    if (!validPeriod(requestedMonth)) {
      setState(() => error = 'Nhập kỳ lương dạng năm-tháng, ví dụ 2026-11.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
      if (!next) clearHistory();
    });
    try {
      final query = Uri(
        queryParameters: {
          'employee_id': requestedEmployee,
          'month': requestedMonth,
          if (next && moreHistory) 'cursor': historyCursor,
        },
      ).query;
      final data = await widget.api.send(
        '${preview ? '/payroll/preview' : '/web/payroll'}?$query',
      );
      if (mounted) {
        setState(() {
          if (preview) {
            if (data['employee_id'] != requestedEmployee ||
                data['period_start'] != '$requestedMonth-01' ||
                data['totals'] is! Map ||
                data['quote_hash'] is! String ||
                (data['quote_hash'] as String).isEmpty) {
              throw const FormatException();
            }
            quote = data;
          } else {
            rows = [if (next) ...rows, ...rowsOf(data)];
            historyCursor = data['cursor'] as String;
            moreHistory = data['has_more'] == true;
            if (rows.isEmpty) unissued = '$requestedMonth-01';
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  OpsClient get client => OpsClient(widget.api);

  Future<void> configure() async {
    final id = employee, period = month.text.trim();
    if (busy || id == null) return;
    if (!validPeriod(period)) {
      setState(() => error = 'Nhập kỳ lương dạng năm-tháng, ví dụ 2026-11.');
      return;
    }
    setState(() {
      busy = true;
      clearHistory();
    });
    Map<String, Object?> data;
    try {
      data = await client.get('/web/payroll', {
        'employee_id': id,
        'month': period,
      });
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
      return;
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (!mounted) return;
    final name = employees.firstWhere((e) => e['id'] == id)['display_name'];
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PayrollRuleDialog(
        client: client,
        employeeId: id,
        employeeName: '$name',
        month: period,
        rule: data['rule'] == null
            ? null
            : Map<String, Object?>.from(data['rule'] as Map),
      ),
    );
    if (saved != true || !mounted) return;
    toast(context, 'Đã lưu cấu hình lương.');
    await load(preview: true);
  }

  /// Gửi một yêu cầu chốt/hủy rồi tải lại lịch sử của kỳ.
  Future<void> command(Map<String, Object?> body, String done) async {
    if (busy) return;
    setState(() {
      busy = sending = true;
      clearHistory();
    });
    final commandId = const Uuid().v7();
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _PayrollCommand(client: client, body: {'id': commandId, ...body}),
    );
    if (!mounted) return;
    setState(() {
      busy = sending = false;
      error = result == ''
          ? null
          : result ??
                'Chưa xác nhận. Xem lại kỳ lương trước khi thao tác tiếp.';
    });
    if (result != '') return;
    toast(context, done);
    await load();
  }

  Future<void> issue() async {
    final current = quote!;
    final period = '${current['period_start']}'.substring(0, 7);
    final total = money((current['totals'] as Map)['total_pay']);
    final ok = await confirmAction(
      context,
      title: 'Chốt lương kỳ $period?',
      message:
          '${current['employee_name']}: $total.\n'
          'Chỉ chốt khi đã đối soát mọi máy bán hàng, kể cả máy đã thu hồi. '
          'Sau khi chốt, muốn sửa chấm công của kỳ này phải hủy chốt.',
      confirm: 'Chốt lương',
    );
    if (!ok || !mounted) return;
    await command({
      'action': 'issue',
      'employee_id': current['employee_id'],
      'month': period,
      'quote_hash': current['quote_hash'],
      'confirm_reconciled': true,
    }, 'Đã chốt lương.');
  }

  Future<void> cancel(Map<String, dynamic> run) async {
    final reason = await askReason(
      context,
      title: 'Hủy phiếu lương đã chốt?',
      confirm: 'Hủy chốt',
    );
    if (reason == null || !mounted) return;
    await command({
      'action': 'void',
      'run_id': run['id'],
      'reason': reason,
    }, 'Đã hủy chốt kỳ lương.');
  }

  /// In đúng bản đã chốt đang xem, kể cả bản đã hủy (phiếu ghi rõ đã hủy).
  Future<void> printSlip(Map<String, dynamic> run) async {
    setState(() => busy = true);
    try {
      final store = await SlipStore.load(client);
      final bytes = await buildPayrollSlip(store: store.name, run: run);
      if (!mounted) return;
      await showSlipPdf(
        context,
        title: 'Phiếu lương · ${run['employee_name']}',
        file: 'phieu-luong-${'${run['period_start']}'.substring(0, 7)}',
        bytes: bytes,
      );
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Nút chốt, hoặc lý do chưa chốt được.
  Widget issueAction() {
    final waiting = [
      for (final d in quote!['devices'] as List? ?? const [])
        if ((d as Map)['checkpoint'] == null) '${d['code']}',
    ];
    final note = quote!['active_run'] != null
        ? 'Kỳ này đã chốt. Bấm Xem kỳ lương để mở phiếu.'
        : quote!['period_complete'] != true
        ? 'Chưa hết tháng nên chỉ xem tạm tính, chưa chốt được.'
        : waiting.isNotEmpty
        ? 'Còn máy chưa gửi hết dữ liệu: ${waiting.join(', ')}.'
        : null;
    if (note != null) {
      return Text(
        note,
        style: const TextStyle(color: AppColors.muted, fontSize: 13),
      );
    }
    return FilledButton(
      onPressed: busy ? null : issue,
      child: const Text('Chốt lương kỳ này'),
    );
  }

  String money(Object? value) => formatWholeVnd(BigInt.parse(value.toString()));

  /// `2026-11-01` → `Kỳ 11/2026`.
  String periodName(Object? start) {
    final s = '$start';
    return s.length < 7 ? s : 'Kỳ ${s.substring(5, 7)}/${s.substring(0, 4)}';
  }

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
        subtitle: 'Cấu hình, dự tính và chốt lương theo từng nhân viên. Chỉ chủ và kế toán xem được.',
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
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        employee = v;
                        clearHistory();
                      }),
              ),
            ),
            SizedBox(
              width: 170,
              child: TextField(
                controller: month,
                enabled: !busy,
                onChanged: (_) => setState(clearHistory),
                decoration: const InputDecoration(
                  labelText: 'Kỳ lương',
                  hintText: '2026-11',
                  helperText: 'Năm-tháng',
                ),
              ),
            ),
            FilledButton(
              onPressed: canLoad ? () => load() : null,
              child: const Text('Xem kỳ lương'),
            ),
            OutlinedButton(
              onPressed: canLoad ? () => load(preview: true) : null,
              child: const Text('Dự tính hiện tại'),
            ),
            OutlinedButton(
              onPressed: canLoad ? configure : null,
              child: const Text('Cấu hình lương'),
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
      BusyBar(busy && !sending),
      if (error != null) ...[
        InlineMessage(
          error!,
          tone: Tone.danger,
          action: employees.isEmpty && !busy
              ? TextButton(onPressed: roster, child: const Text('Thử lại'))
              : null,
        ),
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
                  '${quote!['employee_name']} · ${periodName(quote!['period_start'])}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: Gap.sm),
                totals(quote!['totals'] as Map),
                const SizedBox(height: Gap.sm),
                issueAction(),
              ],
            ),
          ),
        ),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.md),
          child: SectionCard(
            title: '${r['employee_name']} · ${periodName(r['period_start'])}',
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
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (r['void_reason'] == null)
                        TextButton(
                          onPressed: busy ? null : () => cancel(r),
                          child: const Text('Hủy chốt'),
                        ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => printSlip(r),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: const Text('In phiếu lương'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      if (!busy && error == null && employees.isEmpty)
        const EmptyState(
          icon: Icons.person_outline,
          title: 'Chưa có nhân viên tại cửa hàng',
        )
      else if (!busy && error == null && quote == null && rows.isEmpty)
        EmptyState(
          icon: Icons.payments_outlined,
          title: unissued.isEmpty
              ? 'Chọn nhân viên và kỳ lương'
              : '${periodName(unissued)} chưa chốt lương',
          message: unissued.isEmpty
              ? 'Bấm Xem kỳ lương để mở phiếu đã chốt, hoặc Dự tính hiện tại để xem tạm tính.'
              : 'Bấm Dự tính hiện tại để xem tạm tính rồi chốt.',
        ),
      if (moreHistory)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: busy ? null : () => load(next: true),
            child: const Text('Lịch sử tiếp'),
          ),
        ),
    ],
  );
}

class _PayrollCommand extends StatefulWidget {
  const _PayrollCommand({required this.client, required this.body});
  final OpsClient client;
  final Map<String, Object?> body;
  @override
  State<_PayrollCommand> createState() => _PayrollCommandState();
}

class _PayrollCommandState extends State<_PayrollCommand> {
  final pending = PendingSubmission(WebOperation.payroll);
  String error = '';
  bool busy = false;
  @override
  void initState() {
    super.initState();
    send();
  }

  Future<void> send() async {
    if (busy || pending.conflict) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, widget.body);
      if (mounted) Navigator.pop(context, '');
    } catch (e) {
      if (!mounted) return;
      if (!pending.pending) {
        Navigator.pop(context, pending.message(e));
        return;
      }
      setState(() {
        busy = false;
        error = pending.message(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.body['action'] == 'issue' ? 'Chốt lương' : 'Hủy chốt lương',
    busy: busy,
    error: error,
    unconfirmed: true,
    retry: pending.conflict ? null : send,
    retryLabel: 'Thử lại cùng yêu cầu',
    actions: const [],
    child: Text(
      busy ? 'Đang kiểm tra kết quả…' : 'Xem lại kỳ lương nếu đóng cửa sổ này.',
    ),
  );
}
