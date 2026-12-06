import 'package:material_ui/material_ui.dart';

import '../../core/friendly_error.dart';
import '../../core/local_service.dart';
import '../employees/personnel_service.dart';

bool isLow(Map<String, Object?> product) =>
    (product['stock'] as int) <= (product['threshold'] as int);

class StockStatus extends StatelessWidget {
  const StockStatus({super.key, required this.low});
  final bool low;
  @override
  Widget build(BuildContext context) {
    final color = low ? const Color(0xffb45309) : const Color(0xff15803d);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          low ? Icons.warning_amber_rounded : Icons.check_circle_outline,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 6),
        Text(low ? 'Sắp hết' : 'Đủ hàng', style: TextStyle(color: color)),
      ],
    );
  }
}

/// Nhập hàng (chỉ tăng) hoặc điều chỉnh (tăng/giảm), giữ form khi có lỗi.
class StockDialog extends StatefulWidget {
  const StockDialog({super.key, required this.service, required this.product});
  final LocalService service;
  final Map<String, Object?> product;
  @override
  State<StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<StockDialog> {
  final quantity = TextEditingController(), reason = TextEditingController();
  String kind = 'receipt';
  String? error;
  bool busy = false;

  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final value = int.tryParse(quantity.text.trim());
    final problem = value == null || value == 0
        ? 'Nhập số lượng là số nguyên khác 0.'
        : kind == 'receipt' && value < 0
        ? 'Nhập hàng chỉ nhận số dương. Muốn giảm tồn, chọn “Điều chỉnh”.'
        : reason.text.trim().isEmpty
        ? 'Nhập lý do.'
        : null;
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.service.adjustStock(
        widget.product['id'] as String,
        value!,
        reason.text,
        kind: kind,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = friendlyError(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stock = widget.product['stock'] as int;
    final value = int.tryParse(quantity.text.trim());
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(
          '${widget.product['name']} / ${widget.product['size']} / ${widget.product['color']}',
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'receipt', label: Text('Nhập hàng')),
                    ButtonSegment(
                      value: 'adjustment',
                      label: Text('Điều chỉnh'),
                    ),
                  ],
                  selected: {kind},
                  onSelectionChanged: busy
                      ? null
                      : (v) => setState(() => kind = v.single),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: quantity,
                  enabled: !busy,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: kind == 'receipt'
                        ? 'Số lượng nhập thêm'
                        : 'Số lượng (+ tăng / − giảm)',
                    helperText: value == null
                        ? 'Tồn hiện tại: $stock'
                        : 'Tồn hiện tại $stock, sau khi ghi: ${stock + value}',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: reason,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    labelText: 'Lý do bắt buộc',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Đã ghi sổ kho thì không xóa được; sai thì điều chỉnh lại.',
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context, false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? 'Đang ghi…' : 'Ghi nhận'),
          ),
        ],
      ),
    );
  }
}

class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key, required this.service});
  final LocalService service;
  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final oldPassword = TextEditingController(),
      newPassword = TextEditingController(),
      confirm = TextEditingController();
  String? error;
  bool busy = false, hidden = true;

  @override
  void dispose() {
    oldPassword.dispose();
    newPassword.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (newPassword.text != confirm.text) {
      setState(() => error = 'Hai lần nhập mật khẩu mới không giống nhau.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.service.changePassword(oldPassword.text, newPassword.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = friendlyError(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('Đổi mật khẩu'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (controller, label) in [
                (oldPassword, 'Mật khẩu cũ'),
                (newPassword, 'Mật khẩu mới (ít nhất 10 ký tự)'),
                (confirm, 'Nhập lại mật khẩu mới'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: controller,
                    enabled: !busy,
                    obscureText: hidden,
                    decoration: InputDecoration(labelText: label),
                  ),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Hiện mật khẩu'),
                value: !hidden,
                onChanged: (v) => setState(() => hidden = v != true),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Đang đổi…' : 'Đổi mật khẩu'),
        ),
      ],
    ),
  );
}
