import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import 'web_ops_widgets.dart';
import 'web_store_page.dart' show parsePercentInput;

/// Cách điền nhanh giá mới cho nhiều size.
enum PriceChange {
  same('Đặt cùng một giá'),
  add('Tăng thêm'),
  subtract('Giảm bớt'),
  addPercent('Tăng theo phần trăm', percent: true),
  subtractPercent('Giảm theo phần trăm', percent: true);

  const PriceChange(this.label, {this.percent = false});
  final String label;
  final bool percent;

  /// [value] là số tiền, hoặc phần trăm nhân 100 (7,5% là 750). Đổi theo phần
  /// trăm làm tròn đến 1.000 đ để không ra giá lẻ. Kết quả không nhỏ hơn 0.
  int apply(int price, int value) {
    if (!percent) {
      return switch (this) {
        same => value,
        add => price + value,
        _ => price > value ? price - value : 0,
      };
    }
    final rate = 10000 + (this == addPercent ? value : -value);
    final exact = BigInt.from(price) * BigInt.from(rate);
    final step = BigInt.from(10000 * 1000);
    final rounded = ((exact + step ~/ BigInt.two) ~/ step).toInt() * 1000;
    // Món dưới 500 đ như nút áo không bị làm tròn về 0.
    return rounded > 0 ? rounded : (exact ~/ BigInt.from(10000)).toInt();
  }
}

class _PriceRow {
  _PriceRow(this.data)
    : price = TextEditingController(text: groupedVnd(intOf(data['price']))),
      cost = TextEditingController(text: groupedVnd(intOf(data['cost']))),
      selected = data['active'] != 0;
  final Map<String, Object?> data;
  final TextEditingController price, cost;
  bool selected;

  String get name => '${data['size']} · ${data['color']}';
  bool get empty => price.text.isEmpty || cost.text.isEmpty;
  bool get changed =>
      parseVnd(price.text) != intOf(data['price']) ||
      parseVnd(cost.text) != intOf(data['cost']);
  bool get belowCost => !empty && parseVnd(price.text) < parseVnd(cost.text);
}

/// Đổi giá bán, giá vốn mọi size của một sản phẩm trong một lần lưu. Trả về số
/// size đã đổi, `false` khi không có gì thay đổi, `null` khi cần tải lại.
class PriceDialog extends StatefulWidget {
  const PriceDialog({
    super.key,
    required this.client,
    required this.productId,
    required this.name,
  });
  final OpsClient client;
  final String productId, name;
  @override
  State<PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<PriceDialog> {
  final pending = PendingSubmission(WebOperation.prices);
  final requestId = const Uuid().v7();
  final value = TextEditingController(),
      reason = TextEditingController(text: 'Điều chỉnh giá');
  List<_PriceRow> rows = [];
  PriceChange change = PriceChange.same;
  bool busy = true, onCost = false;
  String error = '';

  int get changed => rows.where((r) => r.changed).length;
  int get selected => rows.where((r) => r.selected).length;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    value.dispose();
    reason.dispose();
    for (final r in rows) {
      r.price.dispose();
      r.cost.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await widget.client.get('/web/catalog', {
        'product_id': widget.productId,
      });
      if (!mounted) return;
      rows = [for (final r in rowsOf(data)) _PriceRow(r)];
    } catch (e) {
      if (mounted) error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void fill() {
    int? amount;
    if (change.percent) {
      final percent = parsePercentInput(value.text);
      if (percent != null && percent > 0) amount = (percent * 100).round();
    } else if (value.text.isNotEmpty) {
      amount = parseVnd(value.text);
    }
    if (amount == null || amount > maxVnd) {
      setState(
        () => error = change.percent
            ? 'Nhập phần trăm lớn hơn 0, tối đa 100.'
            : 'Nhập số tiền cần đổi.',
      );
      return;
    }
    setState(() {
      error = '';
      for (final r in rows.where((r) => r.selected)) {
        final field = onCost ? r.cost : r.price;
        // Luôn tính từ giá đang lưu, bấm hai lần không cộng dồn.
        final before = intOf(r.data[onCost ? 'cost' : 'price']);
        field.text = groupedVnd(change.apply(before, amount!));
      }
    });
  }

  Future<void> save() async {
    if (busy || pending.conflict) return;
    final edited = [
      for (final r in rows)
        if (r.changed) r,
    ];
    final missing = rows.where((r) => r.empty).firstOrNull;
    if (!pending.pending) {
      final problem = missing != null
          ? 'Nhập đủ giá bán và giá vốn cho size ${missing.name}.'
          : edited.isEmpty
          ? 'Chưa đổi giá size nào.'
          : reason.text.trim().isEmpty
          ? 'Nhập lý do đổi giá.'
          : '';
      if (problem.isNotEmpty) {
        setState(() => error = problem);
        return;
      }
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, {
        'id': requestId,
        'product_id': widget.productId,
        'reason': reason.text.trim(),
        'prices': [
          for (final r in edited)
            {
              'id': '${r.data['id']}',
              'price': parseVnd(r.price.text),
              'cost': parseVnd(r.cost.text),
              'base_lww': '${r.data['lww_key']}',
            },
        ],
      });
      if (mounted) Navigator.pop<Object>(context, edited.length);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pending.message(e);
        });
      }
    }
  }

  Widget row(_PriceRow r, bool wide) {
    final fields = [
      for (final (controller, label) in [
        (r.price, 'Giá bán'),
        (r.cost, 'Giá vốn'),
      ])
        MoneyField(
          controller: controller,
          label: label,
          enabled: !busy,
          onChanged: (_) => setState(() => error = ''),
        ),
    ];
    final title = CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: r.selected,
      onChanged: busy ? null : (v) => setState(() => r.selected = v ?? false),
      title: Text(r.name),
      subtitle: Text(
        [
          '${r.data['sku']}',
          if (r.data['active'] == 0) 'ngừng bán',
          if (r.changed) 'giá cũ ${vnd(intOf(r.data['price']))}',
          if (r.belowCost) 'giá bán thấp hơn giá vốn',
        ].join(' · '),
        style: TextStyle(
          color: r.belowCost ? AppColors.danger : AppColors.muted,
          fontSize: 13,
        ),
      ),
    );
    final inputs = Row(
      children: [
        Expanded(child: fields[0]),
        const SizedBox(width: 10),
        Expanded(child: fields[1]),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: wide
          ? Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 12),
                SizedBox(width: 320, child: inputs),
              ],
            )
          : Column(children: [title, inputs]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final all = selected == rows.length;
    return OpsDialog(
      title: 'Đổi giá · ${widget.name}',
      width: 720,
      busy: busy,
      error: error,
      unconfirmed: pending.pending,
      retry: pending.conflict ? null : save,
      retryLabel: 'Thử lưu lại',
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => Navigator.pop<Object>(context, pending.closed),
          child: const Text('Đóng'),
        ),
        if (rows.isEmpty && !busy)
          FilledButton(onPressed: load, child: const Text('Thử lại'))
        else
          FilledButton(
            onPressed: busy || changed == 0 ? null : save,
            child: Text(changed == 0 ? 'Lưu giá' : 'Lưu giá $changed size'),
          ),
      ],
      child: rows.isEmpty
          ? const SizedBox(height: 60)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Giá mới dùng chung cho mọi cửa hàng. Hóa đơn đã bán giữ nguyên giá cũ.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 12),
                AdaptiveFormFields(
                  fields: [
                    DropdownButtonFormField<PriceChange>(
                      initialValue: change,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Cách đổi'),
                      items: [
                        for (final c in PriceChange.values)
                          DropdownMenuItem(
                            value: c,
                            child: Text(
                              c.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (v) => setState(() {
                              if (v!.percent != change.percent) value.clear();
                              change = v;
                              error = '';
                            }),
                    ),
                    if (change.percent)
                      TextField(
                        controller: value,
                        enabled: !busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Phần trăm',
                          suffixText: '%',
                        ),
                      )
                    else
                      MoneyField(
                        controller: value,
                        label: 'Số tiền',
                        enabled: !busy,
                      ),
                    DropdownButtonFormField<bool>(
                      initialValue: onCost,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Áp dụng'),
                      items: const [
                        DropdownMenuItem(value: false, child: Text('Giá bán')),
                        DropdownMenuItem(value: true, child: Text('Giá vốn')),
                      ],
                      onChanged: busy
                          ? null
                          : (v) => setState(() => onCost = v ?? false),
                    ),
                  ],
                  action: OutlinedButton(
                    onPressed: busy || selected == 0 ? null : fill,
                    child: Text('Điền $selected size'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  change.percent
                      ? 'Tính từ giá đang lưu, làm tròn đến 1.000 đ. Có thể sửa lại từng size bên dưới trước khi lưu.'
                      : 'Có thể sửa lại từng size bên dưới trước khi lưu.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                if (rows.length > 1)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            for (final r in rows) {
                              r.selected = !all;
                            }
                          }),
                    child: Text(all ? 'Bỏ chọn hết' : 'Chọn hết'),
                  ),
                const Divider(),
                for (final r in rows) row(r, wide),
                const Divider(),
                const SizedBox(height: 8),
                TextField(
                  controller: reason,
                  enabled: !busy,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Lý do đổi giá'),
                ),
              ],
            ),
    );
  }
}
