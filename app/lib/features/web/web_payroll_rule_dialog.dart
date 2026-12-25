import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/ui/app_theme.dart';
import 'web_ops_widgets.dart';

/// Cấu hình lương của một nhân viên, áp dụng từ kỳ [month] trở đi.
/// Trả về `true` khi đã lưu.
class PayrollRuleDialog extends StatefulWidget {
  const PayrollRuleDialog({
    super.key,
    required this.client,
    required this.employeeId,
    required this.employeeName,
    required this.month,
    this.rule,
  });
  final OpsClient client;
  final String employeeId, employeeName, month;

  /// Trường `rule` của `GET /web/payroll` (null khi chưa cấu hình).
  final Map<String, Object?>? rule;
  @override
  State<PayrollRuleDialog> createState() => _PayrollRuleDialogState();
}

class _PayrollRuleDialogState extends State<PayrollRuleDialog> {
  final salary = TextEditingController(),
      days = TextEditingController(text: '26'),
      commission = TextEditingController(text: '0');
  final tiers = <(TextEditingController, TextEditingController)>[];
  final pending = PendingSubmission(WebOperation.payroll);
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    final config = widget.rule?['config'] as Map?;
    if (config == null) return;
    salary.text = groupedVnd(intOf(config['base_salary']));
    days.text = '${config['standard_days']}';
    final bps = intOf(config['commission_bps']);
    commission.text = bps % 100 == 0 ? '${bps ~/ 100}' : '${bps / 100}';
    for (final tier in config['bonus_tiers'] as List) {
      tiers.add((
        TextEditingController(
          text: groupedVnd(intOf((tier as Map)['threshold'])),
        ),
        TextEditingController(text: groupedVnd(intOf(tier['amount']))),
      ));
    }
  }

  @override
  void dispose() {
    salary.dispose();
    days.dispose();
    commission.dispose();
    for (final tier in tiers) {
      tier.$1.dispose();
      tier.$2.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy || pending.conflict) return;
    final standard = int.tryParse(days.text) ?? 0;
    final percent = double.tryParse(
      commission.text.trim().replaceAll(',', '.'),
    );
    final bonus = [
      for (final tier in tiers)
        {'threshold': parseVnd(tier.$1.text), 'amount': parseVnd(tier.$2.text)},
    ]..sort((a, b) => a['threshold']!.compareTo(b['threshold']!));
    var message = '';
    if (salary.text.isEmpty) {
      message = 'Nhập lương cơ bản (có thể là 0).';
    } else if (standard < 1 || standard > 31) {
      message = 'Ngày công chuẩn từ 1 đến 31.';
    } else if (!RegExp(r'^\d{1,3}([.,]\d{1,2})?$')
        .hasMatch(commission.text.trim())) {
      message = 'Nhập hoa hồng với tối đa 2 chữ số sau dấu phẩy.';
    } else if (percent == null ||
        !percent.isFinite ||
        percent < 0 ||
        percent > 100) {
      message = 'Hoa hồng từ 0 đến 100%.';
    } else if (tiers.any((t) => t.$1.text.isEmpty || t.$2.text.isEmpty)) {
      message = 'Nhập đủ doanh số và tiền thưởng cho từng mức.';
    } else if ({for (final t in bonus) t['threshold']}.length != bonus.length) {
      message = 'Hai mức thưởng không được trùng doanh số.';
    }
    if (message.isNotEmpty) {
      setState(() => error = message);
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, {
        'action': 'rule',
        'id': const Uuid().v7(),
        'employee_id': widget.employeeId,
        'effective_month': widget.month,
        'previous_id': widget.rule?['previous_id'],
        'config': {
          'base_salary': parseVnd(salary.text),
          'standard_days': standard,
          'commission_bps': (percent! * 100).round(),
          'bonus_tiers': bonus,
        },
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
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: OpsDialog(
      title: 'Cấu hình lương',
      busy: busy,
      error: error,
      unconfirmed: pending.pending,
      retry: pending.conflict ? null : save,
      retryLabel: 'Thử lưu lại',
      width: 460,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: const Text('Lưu cấu hình'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.employeeName} · áp dụng từ kỳ ${widget.month}',
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: Gap.md),
          MoneyField(
            controller: salary,
            label: 'Lương cơ bản một tháng',
            enabled: !busy,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Gap.md),
          MoneyField(
            controller: days,
            label: 'Ngày công chuẩn',
            money: false,
            enabled: !busy,
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: commission,
            enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Hoa hồng trên doanh số',
              suffixText: '%',
            ),
          ),
          const SizedBox(height: Gap.md),
          for (final tier in tiers)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: MoneyField(
                      controller: tier.$1,
                      label: 'Doanh số từ',
                      enabled: !busy,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: MoneyField(
                      controller: tier.$2,
                      label: 'Thưởng',
                      enabled: !busy,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bỏ mức thưởng',
                    onPressed: busy
                        ? null
                        : () {
                            setState(() => tiers.remove(tier));
                            tier.$1.dispose();
                            tier.$2.dispose();
                          },
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
          if (tiers.length < 20)
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () => setState(
                      () => tiers.add((
                        TextEditingController(),
                        TextEditingController(),
                      )),
                    ),
              icon: const Icon(Icons.add),
              label: const Text('Thêm mức thưởng'),
            ),
        ],
      ),
    ),
  );
}

/// Hỏi lý do (bắt buộc) trước một thao tác hủy. Trả về null khi quay lại.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String confirm,
}) => showDialog<String>(
  context: context,
  builder: (_) => _ReasonDialog(title: title, confirm: confirm),
);

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.confirm});
  final String title, confirm;
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final reason = TextEditingController();

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: reason,
      autofocus: true,
      maxLength: 200,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(labelText: 'Lý do'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
        onPressed: reason.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, reason.text.trim()),
        child: Text(widget.confirm),
      ),
    ],
  );
}
