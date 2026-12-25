import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';
import 'web_shift_page.dart' show vnToday;

/// Kho hàng: xem tồn cửa hàng/quầy trình duyệt, nhập hàng và điều chỉnh kho.
class WebStockPage extends StatefulWidget {
  const WebStockPage({super.key, required this.api, required this.canWrite});
  final CloudApi api;
  final bool canWrite;
  @override
  State<WebStockPage> createState() => _WebStockPageState();
}

class _WebStockPageState extends State<WebStockPage>
    with WebResultList<WebStockPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/stock';
  bool lowOnly = false;
  @override
  Map<String, String> get filters => {if (lowOnly) 'low': '1'};
  @override
  void acceptRows(Map<String, Object?> data) =>
      rows = sortByNameVi(rowsOf(data));

  Future<void> record(String kind) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StockDialog(client: client, kind: kind),
    );
    if (!mounted || saved == false) return;
    if (saved == true) {
      toast(context, switch (kind) {
        'receipt' => 'Đã nhập hàng.',
        'count' => 'Đã lưu kiểm kê.',
        _ => 'Đã điều chỉnh kho.',
      });
    }
    await refreshPage();
  }

  void openCard(Map<String, Object?> row) => showDialog<void>(
    context: context,
    builder: (_) => _StockCardDialog(client: client, row: row),
  );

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
          subtitle: 'Có thể bán trên Web = tại quầy Web trừ hàng đang giữ tại quầy. Bấm vào mặt hàng để xem thẻ kho.',
          actions: [
            if (widget.canWrite) ...[
              FilledButton.icon(
                onPressed: busy ? null : () => record('receipt'),
                icon: const Icon(Icons.move_to_inbox_outlined),
                label: const Text('Nhập hàng'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => record('count'),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Kiểm kê'),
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
            '$lowCount mặt hàng trên trang này sắp hết hoặc đã hết.',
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
                  onChanged: searchChanged,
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
                onSelected: (v) {
                  lowOnly = v;
                  load();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        pager,
        BusyBar(busy),
        if (error.isNotEmpty) listError,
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
            onRowTap: (i) => openCard(shown[i]),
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

const _movements = {
  'receipt': 'Nhập hàng',
  'adjustment': 'Điều chỉnh',
  'sale': 'Bán hàng',
  'return': 'Khách trả',
  'transfer_out': 'Chuyển đi',
  'transfer_in': 'Nhận chuyển',
};

/// Thẻ kho của một size: từng lần nhập, bán, trả, chuyển và số tồn sau đó.
class _StockCardDialog extends StatefulWidget {
  const _StockCardDialog({required this.client, required this.row});
  final OpsClient client;
  final Map<String, Object?> row;
  @override
  State<_StockCardDialog> createState() => _StockCardDialogState();
}

class _StockCardDialogState extends State<_StockCardDialog> {
  Map<String, Object?>? data;
  bool busy = false;
  String error = '';
  int page = 1, wanted = 1;

  @override
  void initState() {
    super.initState();
    load(1);
  }

  Future<void> load(int target) async {
    setState(() {
      busy = true;
      error = '';
      wanted = target;
    });
    try {
      final result = await widget.client.get('/web/stock', {
        'history': '${widget.row['id']}',
        if (target > 1) 'page': '$target',
      });
      if ((result['variant'] as Map)['id'] != widget.row['id']) {
        throw const FormatException();
      }
      data = result;
      page = target;
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = data;
    final variant = result == null
        ? widget.row
        : Map<String, Object?>.from(result['variant'] as Map);
    final rows = result == null ? const [] : rowsOf(result);
    final held = intOf(variant['reserved_quantity']);
    return OpsDialog(
      title:
          'Thẻ kho · ${widget.row['name']} · ${widget.row['size']}/${widget.row['color']}',
      width: 820,
      busy: busy,
      error: error,
      actions: [
        if (error.isNotEmpty)
          FilledButton(
            onPressed: busy ? null : () => load(wanted),
            child: const Text('Thử lại'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KeyValue('Mã hàng', '${variant['sku']}'),
          KeyValue('Tồn cửa hàng', '${intOf(variant['store_quantity'])}'),
          KeyValue(
            'Tại quầy Web',
            '${intOf(variant['device_quantity'])}${held > 0 ? ' (đang giữ $held)' : ''}',
          ),
          const SizedBox(height: 8),
          if (result != null) ...[
            ResultPager(
              page: page,
              more: result['has_more'] == true,
              busy: busy,
              onPage: load,
            ),
            if (rows.isEmpty)
              const EmptyState(
                icon: Icons.history,
                title: 'Chưa có lần nhập hoặc bán nào',
              )
            else
              AppTable(
                columns: const [
                  'Thao tác',
                  'Thay đổi',
                  'Tồn sau đó',
                  'Thời gian',
                  'Chi tiết',
                ],
                rightAligned: const {1, 2},
                rows: [
                  for (final r in rows)
                    [
                      _movements[r['kind']] ?? 'Khác',
                      '${intOf(r['quantity']) > 0 ? '+' : ''}${intOf(r['quantity'])}',
                      '${intOf(r['balance'])}',
                      dayText(r['created_at']),
                      [
                        r['document_code'] == null
                            ? '${r['reason'] ?? ''}'
                            : DocumentRef(r['document_code']).title,
                        '${r['user_name'] ?? ''}',
                        if (r['own'] != 1) '${r['device_name'] ?? 'Máy khác'}',
                      ].where((e) => e.isNotEmpty).join(' · '),
                    ],
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// Máy chủ nhận tối đa ngần này dòng trong một phiếu kho.
const _maxLines = 50;

class _Line {
  _Line(this.row, {this.counting = false, String text = '1'})
    : controller = TextEditingController(text: text);

  /// Kiểm kê: ô số là số đếm được, phần thay đổi là chênh lệch so với sổ.
  final bool counting;
  bool decrease = false;
  Map<String, Object?> row;
  final TextEditingController controller;
  int? get typed => int.tryParse(controller.text);
  int get current => intOf(row['device_quantity']);
  int get held => intOf(row['reserved_quantity']);
  int get available => current + quantity - held;
  int get quantity => counting
      ? (typed ?? current) - current
      : (decrease ? -1 : 1) * (typed ?? 0);

  String get status {
    if (!counting) {
      return 'Quầy từ $current thành ${current + quantity}\nĐang giữ $held · Còn bán $available';
    }
    final elsewhere = intOf(row['store_quantity']) - current;
    return [
      'Trên sổ $current${held > 0 ? ', gồm $held đang giữ' : ''}',
      if (elsewhere > 0) 'Máy khác có $elsewhere, không đếm ở đây',
      typed == null
          ? 'Chưa nhập số đếm'
          : quantity == 0
          ? 'Khớp với sổ'
          : quantity > 0
          ? 'Thừa $quantity'
          : 'Thiếu ${-quantity}',
    ].join('\n');
  }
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
  bool get counting => widget.kind == 'count';
  int get changedLines => lines.where((l) => l.quantity != 0).length;

  @override
  void initState() {
    super.initState();
    if (widget.kind == 'receipt') reason.text = 'Nhập hàng';
    if (counting) reason.text = 'Kiểm kê ${formatDate(vnToday())}';
  }

  /// Chọn size trong danh sách. Kiểm kê để trống ô đếm để không ghi nhầm.
  void pick(Map<String, Object?> row, {bool scanned = false}) {
    // Phiếu đã gửi đi thì mã quét thêm không còn nằm trong phiếu đó.
    if (busy) return;
    final existing = lines.where((l) => l.row['id'] == row['id']).firstOrNull;
    if (existing != null) {
      // Quét liên tiếp cùng một mã khi kiểm kê là đếm thêm một cái.
      if (counting && scanned) {
        setState(() {
          existing.controller.text = '${(existing.typed ?? 0) + 1}';
          error = '';
        });
      }
      return;
    }
    if (lines.length >= _maxLines) {
      setState(
        () => error =
            'Mỗi phiếu tối đa $_maxLines dòng. Lưu phiếu này rồi lập phiếu tiếp.',
      );
      return;
    }
    setState(() {
      error = '';
      final line = _Line(
        row,
        counting: counting,
        text: counting && !scanned ? '' : '1',
      );
      counting ? lines.insert(0, line) : lines.add(line);
    });
  }

  /// Tồn đã đổi trong lúc đếm: lấy lại số trên sổ, giữ nguyên số đã đếm. Đủ mọi
  /// dòng mới thay, để số đang xem luôn là số dùng để tính chênh lệch.
  Future<void> refreshLines() async {
    final counted = [...lines];
    final fresh = await Future.wait([
      for (final l in counted)
        widget.client.get('/web/stock', {'history': '${l.row['id']}'}),
    ]);
    for (final (i, data) in fresh.indexed) {
      counted[i].row = {
        ...counted[i].row,
        ...Map<String, Object?>.from(data['variant'] as Map),
      };
    }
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
    if (counting && lines.any((l) => l.typed == null)) {
      setState(() => error = 'Nhập số đếm được cho từng dòng.');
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
        () => error = counting
            ? 'Số đếm ít hơn số đang giữ cho khách. Giải phóng phiếu giữ hàng trước rồi lưu lại.'
            : 'Không thể giảm quá số hàng còn bán được tại quầy.',
      );
      return;
    }
    if (!counting && lines.any((l) => l.quantity == 0)) {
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
        'kind': counting ? 'adjustment' : widget.kind,
        'reason': reason.text.trim(),
        'lines': [
          for (final l in lines)
            if (!counting || l.quantity != 0)
              {
                'variant_id': '${l.row['id']}',
                'quantity': l.quantity,
                if (counting) 'expected': l.current,
              },
        ],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (e is CloudError && e.code == 'STOCK_CHANGED') {
        try {
          await refreshLines();
        } catch (_) {
          // Giữ số cũ; lần lưu sau máy chủ vẫn kiểm tra lại.
        }
      }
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
      title: receipt
          ? 'Nhập hàng vào quầy trình duyệt'
          : counting
          ? 'Kiểm kê kho quầy'
          : 'Điều chỉnh kho quầy',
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
          onPressed: busy || scanning || (counting && changedLines == 0)
              ? null
              : save,
          child: Text(
            receipt
                ? 'Xác nhận nhập hàng'
                : counting
                ? 'Lưu $changedLines dòng lệch'
                : 'Xác nhận điều chỉnh',
          ),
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
                  : counting
                  ? 'Quét từng cái để đếm, hoặc chọn size rồi nhập số đếm được. Đếm cả hàng đang giữ cho khách. Chỉ dòng lệch được ghi vào sổ kho.'
                  : 'Chọn tăng hoặc giảm cho từng size rồi nhập số lượng. Không thể giảm phần hàng đang giữ.',
            ),
            ProductPicker(
              client: widget.client,
              path: '/web/stock',
              onScanning: (v) => setState(() => scanning = v),
              inCart: {for (final l in lines) "${l.row['id']}": 1},
              maxHeight: 200,
              hint:
                  'Tìm sản phẩm cần ${receipt
                      ? 'nhập'
                      : counting
                      ? 'đếm'
                      : 'điều chỉnh'}',
              onPick: pick,
              onScan: (r) => pick(r, scanned: true),
            ),
            const SizedBox(height: 8),
            for (final l in lines) ...[
              if (!receipt && !counting)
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
                        '${l.row['name']} · ${l.row['size']}/${l.row['color']}\n${l.status}',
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
                        decoration: InputDecoration(
                          labelText: counting ? 'Đếm được' : 'Số lượng',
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
