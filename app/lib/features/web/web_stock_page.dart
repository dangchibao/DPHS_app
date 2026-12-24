import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

/// Kho hàng: xem tồn cửa hàng/quầy trình duyệt, nhập hàng và điều chỉnh kho.
class WebStockPage extends StatefulWidget {
  const WebStockPage({super.key, required this.api, required this.canWrite});
  final CloudApi api;
  final bool canWrite;
  @override
  State<WebStockPage> createState() => _WebStockPageState();
}

class _WebStockPageState extends State<WebStockPage> {
  late final client = OpsClient(widget.api);
  final search = TextEditingController();
  List<Map<String, Object?>> rows = [];
  bool busy = false, lowOnly = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  int _latest = 0;
  Future<void> load() async {
    final ticket = ++_latest;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/stock', {
        'search': search.text.trim(),
      });
      if (mounted && ticket == _latest) {
        setState(() => rows = sortByNameVi(rowsOf(data)));
      }
    } catch (e) {
      if (mounted && ticket == _latest) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && ticket == _latest) setState(() => busy = false);
    }
  }

  Future<void> record(String kind) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StockDialog(client: client, kind: kind),
    );
    if (saved == true && mounted) {
      toast(
        context,
        kind == 'receipt' ? 'Đã nhập hàng.' : 'Đã điều chỉnh kho.',
      );
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    bool low(Map<String, Object?> r) =>
        intOf(r['store_quantity']) <= intOf(r['low_stock_threshold']);
    final shown = [
      for (final r in rows)
        if (!lowOnly || low(r)) r,
    ];
    final lowCount = rows.where(low).length;
    return PageBody(
      children: [
        PageHeader(
          title: 'Kho hàng',
          subtitle:
              'Có thể bán trên Web = tại quầy Web trừ hàng đang giữ tại quầy.',
          actions: [
            if (widget.canWrite) ...[
              FilledButton.icon(
                onPressed: busy ? null : () => record('receipt'),
                icon: const Icon(Icons.move_to_inbox_outlined),
                label: const Text('Nhập hàng'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => record('adjustment'),
                icon: const Icon(Icons.tune),
                label: const Text('Điều chỉnh kho'),
              ),
            ],
          ],
        ),
        if (lowCount > 0)
          InlineMessage(
            '$lowCount mặt hàng sắp hết hoặc đã hết.',
            tone: Tone.warning,
          ),
        SectionCard(
          child: Wrap(
            spacing: Gap.md,
            runSpacing: Gap.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 360,
                child: SearchBox(
                  controller: search,
                  hint: 'Tìm theo tên, mã, size, màu',
                  onChanged: (_) {},
                  onSubmitted: (_) => load(),
                ),
              ),
              OutlinedButton(
                onPressed: busy ? null : load,
                child: const Text('Tìm'),
              ),
              FilterChip(
                label: const Text('Chỉ hàng sắp hết'),
                selected: lowOnly,
                onSelected: (v) => setState(() => lowOnly = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        BusyBar(busy),
        if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
        if (shown.isEmpty && !busy && error.isEmpty)
          const EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Không có mặt hàng phù hợp',
          )
        else
          AppTable(
            columns: const [
              'Sản phẩm và mã',
              'Tồn kho',
              'Quầy',
              'Giữ',
              'Còn bán',
              'Tình trạng',
            ],
            rightAligned: const {1, 2, 3, 4},
            rows: [
              for (final r in shown)
                [
                  '${r['name']} · ${r['size']}/${r['color']}\n${r['sku']}',
                  '${r['store_quantity']}',
                  '${r['device_quantity']}',
                  r.containsKey('reserved_quantity')
                      ? '${intOf(r['reserved_quantity'])}'
                      : 'Chưa rõ',
                  r.containsKey('reserved_quantity')
                      ? '${intOf(r['device_quantity']) - intOf(r['reserved_quantity'])}'
                      : 'Chưa rõ',
                  intOf(r['store_quantity']) <= 0
                      ? 'Hết hàng'
                      : low(r)
                      ? 'Sắp hết'
                      : 'Còn hàng',
                ],
            ],
            badge: (c, v) => c == 5
                ? StatusPill(
                    v,
                    tone: v == 'Hết hàng'
                        ? Tone.danger
                        : v == 'Sắp hết'
                        ? Tone.warning
                        : Tone.success,
                  )
                : c == 0
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Text(v),
                  )
                : Text(v),
          ),
      ],
    );
  }
}

class _Line {
  _Line(this.row);
  bool decrease = false;
  final Map<String, Object?> row;
  final controller = TextEditingController(text: '1');
  int get current => intOf(row['device_quantity']);
  int get held => intOf(row['reserved_quantity']);
  int get available => current + quantity - held;
  int get quantity =>
      (decrease ? -1 : 1) * (int.tryParse(controller.text) ?? 0);
}

class _StockDialog extends StatefulWidget {
  const _StockDialog({required this.client, required this.kind});
  final OpsClient client;
  final String kind;
  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  final lines = <_Line>[];
  final reason = TextEditingController();
  final requestId = const Uuid().v7();
  final submission = PendingSubmission(WebOperation.stock);
  bool busy = false, scanning = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    if (widget.kind == 'receipt') reason.text = 'Nhập hàng';
  }

  @override
  void dispose() {
    reason.dispose();
    for (final l in lines) {
      l.controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy || scanning) return;
    if (lines.isEmpty) {
      setState(() => error = 'Chọn ít nhất một mặt hàng.');
      return;
    }
    if (reason.text.trim().isEmpty) {
      setState(() => error = 'Nhập lý do.');
      return;
    }
    if (lines.any(
      (l) =>
          l.quantity.abs() > 1000000 ||
          (widget.kind == 'receipt' && l.quantity < 0),
    )) {
      setState(
        () => error = 'Kiểm tra số lượng. Mỗi dòng tối đa 1.000.000 sản phẩm.',
      );
      return;
    }
    if (lines.any((l) => l.quantity < 0 && l.available < 0)) {
      setState(
        () => error = 'Không thể giảm quá số hàng còn bán được tại quầy.',
      );
      return;
    }
    if (lines.any((l) => l.quantity == 0)) {
      setState(() => error = 'Số lượng không được bằng 0.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await submission.post(widget.client, {
        'id': requestId,
        'kind': widget.kind,
        'reason': reason.text.trim(),
        'lines': [
          for (final l in lines)
            {'variant_id': '${l.row['id']}', 'quantity': l.quantity},
        ],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = submission.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = widget.kind == 'receipt';
    return OpsDialog(
      title: receipt ? 'Nhập hàng vào quầy trình duyệt' : 'Điều chỉnh kho quầy',
      width: 640,
      busy: busy,
      unconfirmed: submission.pending,
      retry: submission.conflict ? null : save,
      error: error,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: busy || scanning ? null : save,
          child: Text(receipt ? 'Xác nhận nhập hàng' : 'Xác nhận điều chỉnh'),
        ),
      ],
      child: IgnorePointer(
        ignoring: busy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InlineMessage(
              receipt
                  ? 'Hàng nhập được cộng vào tồn cửa hàng và vào quầy trình duyệt để bán ngay trên Web.'
                  : 'Chọn tăng hoặc giảm cho từng size rồi nhập số lượng. Không thể giảm phần hàng đang giữ.',
            ),
            ProductPicker(
              client: widget.client,
              path: '/web/stock',
              onScanning: (v) => setState(() => scanning = v),
              inCart: {for (final l in lines) "${l.row['id']}": 1},
              maxHeight: 200,
              hint: 'Tìm sản phẩm cần ${receipt ? 'nhập' : 'điều chỉnh'}',
              onPick: (r) {
                if (lines.any((l) => l.row['id'] == r['id'])) return;
                setState(() => lines.add(_Line(r)));
              },
            ),
            const SizedBox(height: 8),
            for (final l in lines) ...[
              if (!receipt)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final decrease in [false, true])
                      ChoiceChip(
                        label: Text(decrease ? 'Giảm kho' : 'Tăng kho'),
                        selected: l.decrease == decrease,
                        onSelected: (_) => setState(() {
                          l.decrease = decrease;
                          error = '';
                        }),
                      ),
                  ],
                ),
              Padding(
                key: ObjectKey(l),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${l.row['name']} · ${l.row['size']}/${l.row['color']}\nQuầy từ ${l.current} thành ${l.current + l.quantity}\nĐang giữ ${l.held} · Còn bán ${l.available}',
                        style: l.available < 0
                            ? TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              )
                            : null,
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: l.controller,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          TextInputFormatter.withFunction(
                            (old, next) =>
                                RegExp(r'^[0-9]*$').hasMatch(next.text)
                                ? next
                                : old,
                          ),
                        ],
                        onChanged: (_) => setState(() => error = ''),
                        decoration: const InputDecoration(
                          labelText: 'Số lượng',
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Bỏ dòng',
                      onPressed: () {
                        setState(() => lines.remove(l));
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          l.controller.dispose();
                        });
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: reason,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Lý do / ghi chú'),
            ),
          ],
        ),
      ),
    );
  }
}
