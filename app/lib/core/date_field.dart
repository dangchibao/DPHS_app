import 'package:material_ui/material_ui.dart';

/// Ô ngày dạng năm-tháng-ngày (giá trị báo cáo vẫn là YYYY-MM-DD) có nút lịch
/// để người dùng chọn ngày thay vì phải gõ đúng định dạng.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.controller,
    required this.label,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _pick(BuildContext context) async {
    final current = DateTime.tryParse(controller.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: label,
      cancelText: 'Đóng',
      confirmText: 'Chọn',
    );
    if (picked != null) controller.text = iso(picked);
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    decoration: InputDecoration(
      labelText: label,
      hintText: 'năm-tháng-ngày',
      suffixIcon: IconButton(
        tooltip: 'Chọn ngày',
        icon: const Icon(Icons.calendar_month_outlined),
        onPressed: enabled ? () => _pick(context) : null,
      ),
    ),
  );
}
