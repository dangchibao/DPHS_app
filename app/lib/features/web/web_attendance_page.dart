import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

DateTime _today() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime(now.year, now.month, now.day);
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _dmy(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

/// Số ngày công từ đơn vị nửa ngày: 0, 1 → 0,5, 2 → 1...
String daysLabel(int units) => '${units ~/ 2}${units.isOdd ? ',5' : ''}';

/// Chấm công nhân viên theo tháng; bản chấm mới nhất của mỗi ngày được tính lương.
class WebAttendancePage extends StatefulWidget {
  const WebAttendancePage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebAttendancePage> createState() => _WebAttendancePageState();
}

class _WebAttendancePageState extends State<WebAttendancePage> {
  late final client = OpsClient(widget.api);
  late DateTime month = () {
    final n = DateTime.now().toUtc().add(const Duration(hours: 7));
    return DateTime(n.year, n.month);
  }();
  List<Map<String, Object?>> rows = [], employees = [], rejections = [];
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      rows = [];
      employees = [];
      rejections = [];
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/attendance', {
        'from': _iso(month),
        'to': _iso(DateTime(month.year, month.month + 1)),
      });
      if (mounted) {
        setState(() {
          rows = rowsOf(data);
          employees = rowsOf(data, 'employees');
          rejections = rowsOf(data, 'rejections');
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void shift(int by) {
    if (busy) return;
    setState(() => month = DateTime(month.year, month.month + by));
    load();
  }

  Future<void> mark([Map<String, Object?>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MarkDialog(
        client: client,
        employees: employees,
        row: row,
        month: month,
      ),
    );
    // Đóng khi chưa có xác nhận: bản chấm công có thể đã ghi, phải xem lại.
    if (saved == false || !mounted) return;
    if (saved == true) toast(context, 'Đã ghi chấm công.');
    load();
  }

  @override
  Widget build(BuildContext context) {
    final totals = <String, int>{};
    final names = <String, String>{};
    for (final r in rows) {
      final id = '${r['employee_id']}';
      names[id] = '${r['display_name']}';
      totals[id] = (totals[id] ?? 0) + intOf(r['day_units']);
    }
    return PageBody(
      children: [
        PageHeader(
          title: 'Chấm công',
          subtitle: 'Chọn nhân viên, ngày và số công. Chấm lại ngày đó để sửa; bản mới nhất được tính lương.',
          actions: [
            FilledButton.icon(
              onPressed:
                  busy ||
                      month.isAfter(_today()) ||
                      !employees.any((e) => e['active'] == 1)
                  ? null
                  : () => mark(),
              icon: const Icon(Icons.how_to_reg_outlined),
              label: const Text('Chấm công'),
            ),
          ],
        ),
        SectionCard(
          child: Row(
            children: [
              IconButton(
                tooltip: 'Tháng trước',
                onPressed: busy ? null : () => shift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  'Tháng ${month.month}/${month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Tháng sau',
                onPressed:
                    busy ||
                        DateTime(month.year, month.month + 1).isAfter(_today())
                    ? null
                    : () => shift(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        BusyBar(busy),
        if (error.isNotEmpty)
          InlineMessage(
            error,
            tone: Tone.danger,
            action: TextButton(onPressed: load, child: const Text('Thử lại')),
          ),
        if (rejections.isNotEmpty)
          InlineMessage(
            '${rejections.length} bản chấm công bị từ chối vì kỳ lương đã chốt: ${rejections.map((r) => '${r['display_name']} ${_dmy('${r['work_day']}')}').join(', ')}.',
            tone: Tone.warning,
          ),
        if (totals.isNotEmpty) ...[
          SectionCard(
            title: 'Tổng công trong tháng',
            child: AppTable(
              columns: const ['Nhân viên', 'Số ngày công'],
              rightAligned: const {1},
              rows: [
                for (final e in totals.entries)
                  [names[e.key]!, daysLabel(e.value)],
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
        ],
        if (rows.isEmpty && !busy && error.isEmpty)
          const EmptyState(
            icon: Icons.event_available_outlined,
            title: 'Chưa có chấm công trong tháng này',
          )
        else if (rows.isNotEmpty)
          AppTable(
            columns: const ['Ngày', 'Nhân viên', 'Công', 'Lý do'],
            rightAligned: const {2},
            onRowTap: (i) => mark(rows[i]),
            rows: [
              for (final r in rows)
                [
                  _dmy('${r['work_day']}'),
                  '${r['display_name']}',
                  daysLabel(intOf(r['day_units'])),
                  '${r['reason']}',
                ],
            ],
          ),
      ],
    );
  }
}

class _MarkDialog extends StatefulWidget {
  const _MarkDialog({
    required this.client,
    required this.employees,
    required this.month,
    this.row,
  });
  final DateTime month;
  final OpsClient client;
  final List<Map<String, Object?>> employees;
  final Map<String, Object?>? row;
  @override
  State<_MarkDialog> createState() => _MarkDialogState();
}

class _MarkDialogState extends State<_MarkDialog> {
  late String? employee = widget.row == null
      ? null
      : '${widget.row!['employee_id']}';
  late DateTime? day = widget.row != null
      ? DateTime.parse('${widget.row!['work_day']}')
      : DateUtils.isSameMonth(widget.month, _today())
      ? _today()
      : null;
  final pending = PendingSubmission(WebOperation.attendance);
  late int units = widget.row == null ? 2 : intOf(widget.row!['day_units']);
  final reason = TextEditingController();
  final requestId = const Uuid().v7();
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    reason.text = widget.row == null ? 'Đi làm' : 'Sửa công';
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || pending.conflict) return;
    if (employee == null) {
      setState(() => error = 'Chọn nhân viên.');
      return;
    }
    if (day == null) {
      setState(() => error = 'Chọn ngày làm việc trong tháng đang xem.');
      return;
    }
    if (reason.text.trim().isEmpty) {
      setState(() => error = 'Nhập lý do.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, {
        'id': requestId,
        'employee_id': employee,
        'day': _iso(day!),
        'units': units,
        'reason': reason.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pending.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Chấm công' : 'Sửa công',
    width: 480,
    busy: busy,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : save,
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, false),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: const Text('Lưu chấm công'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: employee,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nhân viên'),
          items: [
            for (final e in widget.employees)
              if (e['active'] == 1 || e['id'] == employee)
                DropdownMenuItem(
                  value: '${e['id']}',
                  child: Text('${e['display_name']}'),
                ),
          ],
          onChanged: busy || widget.row != null
              ? null
              : (v) => setState(() => employee = v),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy || widget.row != null
              ? null
              : () async {
                  final end = DateTime(
                    widget.month.year,
                    widget.month.month + 1,
                    0,
                  );
                  final today = _today();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: day ?? widget.month,
                    firstDate: widget.month,
                    lastDate: end.isBefore(today) ? end : today,
                  );
                  if (mounted && picked != null) {
                    setState(() {
                      day = picked;
                      error = '';
                    });
                  }
                },
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(
            day == null
                ? 'Chọn ngày · ${widget.month.month}/${widget.month.year}'
                : 'Ngày ${_dmy(_iso(day!))}',
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 2, label: Text('1 ngày')),
            ButtonSegment(value: 1, label: Text('Nửa ngày')),
            ButtonSegment(value: 0, label: Text('Nghỉ')),
          ],
          selected: {units},
          onSelectionChanged: busy
              ? null
              : (v) => setState(() => units = v.first),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: reason,
          enabled: !busy,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Lý do / ghi chú'),
        ),
      ],
    ),
  );
}
