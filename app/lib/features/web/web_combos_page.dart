import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

/// Một nhóm combo đã chọn tại quầy: bộ nào, mỗi món chọn biến thể (size/màu) nào.
class ComboChoice {
  ComboChoice(this.rule, this.picks, this.quantity);
  final Map<String, Object?> rule;
  final List<Map<String, Object?>> picks;
  final int quantity;

  List<Map<String, Object?>> get parts => (rule['parts'] as List)
      .map((p) => Map<String, Object?>.from(p as Map))
      .toList();

  /// Số lượng biến thể thứ [index] cần có trong giỏ cho nhóm này.
  int need(int index) => intOf(parts[index]['quantity']) * quantity;

  Map<String, Object?> toJson() => {
    'rule_id': rule['id'],
    'picks': [for (final p in picks) '${p['id']}'],
    'quantity': quantity,
  };
}

/// Quản lý combo đồng phục: tạo, sửa giá/thành phần, ngừng bán.
class WebCombosPage extends StatefulWidget {
  const WebCombosPage({super.key, required this.api, required this.canEdit});
  final CloudApi api;
  final bool canEdit;
  @override
  State<WebCombosPage> createState() => _WebCombosPageState();
}

class _WebCombosPageState extends State<WebCombosPage> {
  late final client = OpsClient(widget.api);
  List<Map<String, Object?>> rows = [], products = [];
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
      products = [];
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/combos');
      if (mounted) {
        setState(() {
          rows = rowsOf(data);
          products = rowsOf(data, 'products');
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _ComboEditor(client: client, products: products, row: row),
    );
    if (saved == false || !mounted) return;
    if (saved == true) toast(context, 'Đã lưu combo.');
    load();
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Combo đồng phục',
        subtitle: 'Bộ nhiều món bán theo một giá. Size và màu từng món được chọn khi bán.',
        actions: [
          if (widget.canEdit)
            FilledButton.icon(
              onPressed: busy || error.isNotEmpty ? null : () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Tạo combo'),
            ),
        ],
      ),
      BusyBar(busy),
      if (error.isNotEmpty)
        InlineMessage(
          error,
          tone: Tone.danger,
          action: TextButton(onPressed: load, child: const Text('Thử lại')),
        ),
      if (rows.isEmpty && !busy && error.isEmpty)
        const EmptyState(
          icon: Icons.inventory_outlined,
          title: 'Chưa có combo nào',
          message: 'Tạo combo để bán trọn bộ đồng phục với giá ưu đãi.',
        )
      else if (rows.isNotEmpty)
        AppTable(
          columns: const ['Combo', 'Giá cả bộ', 'Gồm', 'Trạng thái'],
          rightAligned: const {1},
          onRowTap: widget.canEdit ? (i) => edit(rows[i]) : null,
          rows: [
            for (final r in rows)
              [
                '${r['name']}',
                vnd(intOf(r['price'])),
                (r['parts'] as List)
                    .map((p) => '${(p as Map)['name']} ×${p['quantity']}')
                    .join(', '),
                r['active'] == 1 ? 'Đang bán' : 'Ngừng bán',
              ],
          ],
          badge: (c, v) => c == 3
              ? StatusPill(
                  v,
                  tone: v == 'Đang bán' ? Tone.success : Tone.neutral,
                )
              : Text(v),
        ),
    ],
  );
}

class _PartEdit {
  _PartEdit(this.productId, int quantity)
    : controller = TextEditingController(text: '$quantity');
  String? productId;
  final TextEditingController controller;
  int get quantity => int.tryParse(controller.text) ?? 0;
}

class _ComboEditor extends StatefulWidget {
  const _ComboEditor({required this.client, required this.products, this.row});
  final OpsClient client;
  final List<Map<String, Object?>> products;
  final Map<String, Object?>? row;
  @override
  State<_ComboEditor> createState() => _ComboEditorState();
}

class _ComboEditorState extends State<_ComboEditor> {
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late final price = TextEditingController(
    text: widget.row == null ? '' : groupedVnd(intOf(widget.row!['price'])),
  );
  late final parts = widget.row == null
      ? [_PartEdit(null, 1)]
      : [
          for (final p in widget.row!['parts'] as List)
            _PartEdit('${(p as Map)['product_id']}', intOf(p['quantity'])),
        ];
  late bool active = widget.row?['active'] != 0;
  late final comboId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final pending = PendingSubmission(WebOperation.combos);
  final requestId = const Uuid().v7();
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    for (final p in parts) {
      p.controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy || pending.conflict) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Nhập tên combo.');
      return;
    }
    if (parts.any((p) => p.productId == null || p.quantity < 1)) {
      setState(() => error = 'Mỗi món cần chọn sản phẩm và số lượng từ 1.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, {
        'id': requestId,
        'combo_id': comboId,
        'update': widget.row != null,
        'base_lww': widget.row?['lww_key'],
        'name': name.text.trim(),
        'price': parseVnd(price.text),
        'active': active,
        'parts': [
          for (final p in parts)
            {'product_id': p.productId, 'quantity': p.quantity},
        ],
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
    title: widget.row == null ? 'Tạo combo' : 'Sửa combo',
    width: 600,
    busy: busy,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : save,
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, pending.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: const Text('Lưu combo'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InlineMessage(
          'Đổi giá hoặc thành phần chỉ áp dụng cho đơn bán sau đó; hóa đơn cũ giữ nguyên.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: name,
          maxLength: 160,
          decoration: const InputDecoration(labelText: 'Tên combo'),
        ),
        MoneyField(controller: price, label: 'Giá cả bộ (VND)'),
        const SizedBox(height: 12),
        const Text(
          'Các món trong bộ',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        for (final p in parts)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(p),
                    initialValue: p.productId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sản phẩm'),
                    items: [
                      for (final pr in widget.products)
                        DropdownMenuItem(
                          value: '${pr['id']}',
                          child: Text(
                            '${pr['name']}${pr['active'] == 0 ? ' (ngừng bán)' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy ? null : (v) => p.productId = v,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: p.controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'SL'),
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ món',
                  onPressed: busy || parts.length == 1
                      ? null
                      : () => setState(() => parts.remove(p)),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy || parts.length >= 20
                ? null
                : () => setState(() => parts.add(_PartEdit(null, 1))),
            icon: const Icon(Icons.add),
            label: const Text('Thêm món'),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đang bán'),
          value: active,
          onChanged: busy ? null : (v) => setState(() => active = v),
        ),
      ],
    ),
  );
}

/// Chọn combo, số bộ và size/màu từng món khi bán.
class ComboPickDialog extends StatefulWidget {
  const ComboPickDialog({
    super.key,
    required this.client,
    required this.combos,
  });
  final OpsClient client;
  final List<Map<String, Object?>> combos;
  @override
  State<ComboPickDialog> createState() => _ComboPickDialogState();
}

class _ComboPickDialogState extends State<ComboPickDialog> {
  Map<String, Object?>? combo;
  final quantity = TextEditingController(text: '1');
  final variants = <String, List<Map<String, Object?>>>{};
  List<String?> picks = [];
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    quantity.dispose();
    super.dispose();
  }

  Future<void> choose(Map<String, Object?>? value) async {
    if (value == null) return;
    setState(() {
      combo = value;
      busy = true;
      error = '';
      picks = [for (final _ in value['parts'] as List) null];
    });
    try {
      for (final p in value['parts'] as List) {
        final id = '${(p as Map)['product_id']}';
        if (variants.containsKey(id)) continue;
        final data = await widget.client.get('/web/sell/products', {
          'product_id': id,
        });
        variants[id] = rowsOf(data);
      }
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void confirm() {
    final q = int.tryParse(quantity.text) ?? 0;
    if (combo == null || q < 1) {
      setState(() => error = 'Chọn combo và số bộ từ 1.');
      return;
    }
    if (picks.any((p) => p == null)) {
      setState(() => error = 'Chọn size/màu cho từng món.');
      return;
    }
    final chosen = <Map<String, Object?>>[];
    final parts = combo!['parts'] as List;
    for (var i = 0; i < parts.length; i++) {
      final list = variants['${(parts[i] as Map)['product_id']}']!;
      final v = list.firstWhere((r) => '${r['id']}' == picks[i]);
      final need = intOf((parts[i] as Map)['quantity']) * q;
      final free = intOf(v['device_quantity']) - intOf(v['reserved_quantity']);
      if (free < need) {
        setState(
          () => error =
              '${v['name']} ${v['size']}/${v['color']}: quầy chỉ còn $free, cần $need.',
        );
        return;
      }
      chosen.add(v);
    }
    Navigator.pop(context, ComboChoice(combo!, chosen, q));
  }

  @override
  Widget build(BuildContext context) {
    final parts = combo == null ? const [] : combo!['parts'] as List;
    return OpsDialog(
      title: 'Thêm combo vào giỏ',
      width: 560,
      busy: busy,
      error: error,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: busy ? null : confirm,
          child: const Text('Thêm vào giỏ'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<Map<String, Object?>>(
            initialValue: combo,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Combo'),
            items: [
              for (final c in widget.combos)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                    '${c['name']} · ${vnd(intOf(c['price']))}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: busy ? null : choose,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 140,
            child: TextField(
              controller: quantity,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Số bộ'),
            ),
          ),
          for (var i = 0; i < parts.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DropdownButtonFormField<String>(
                key: ValueKey('${combo!['id']}-$i'),
                initialValue: picks[i],
                isExpanded: true,
                decoration: InputDecoration(
                  labelText:
                      '${(parts[i] as Map)['name']} ×${(parts[i] as Map)['quantity']}',
                ),
                items: [
                  for (final v
                      in variants['${(parts[i] as Map)['product_id']}'] ??
                          const <Map<String, Object?>>[])
                    DropdownMenuItem(
                      value: '${v['id']}',
                      child: Text(
                        '${v['size']}/${v['color']} · còn ${intOf(v['device_quantity']) - intOf(v['reserved_quantity'])}',
                      ),
                    ),
                ],
                onChanged: busy ? null : (v) => setState(() => picks[i] = v),
              ),
            ),
        ],
      ),
    );
  }
}
