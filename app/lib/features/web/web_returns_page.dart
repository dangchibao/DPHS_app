import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

/// Đổi/trả hàng và hủy hóa đơn trên Web.
class WebReturnsPage extends StatefulWidget {
  const WebReturnsPage({super.key, required this.api, required this.canVoid});
  final CloudApi api;
  final bool canVoid;
  @override
  State<WebReturnsPage> createState() => _WebReturnsPageState();
}

class _WebReturnsPageState extends State<WebReturnsPage> {
  late final client = OpsClient(widget.api);
  final search = TextEditingController();
  List<Map<String, Object?>> rows = [], history = [];
  bool busy = false, showHistory = false;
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

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final list = await client.get('/web/returns', {
        'search': search.text.trim(),
      });
      final past = await client.get('/web/returns', {'history': '1'});
      if (!mounted) return;
      setState(() {
        rows = rowsOf(list);
        history = rowsOf(past);
      });
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(String id, {bool voidMode = false}) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReturnFlowDialog(
        client: client,
        documentId: id,
        voidMode: voidMode,
        canVoid: widget.canVoid,
      ),
    );
    if (done == true) {
      if (mounted) {
        toast(context, voidMode ? 'Đã hủy hóa đơn.' : 'Đã lưu phiếu đổi/trả.');
      }
      await load();
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Đổi trả hàng',
        subtitle: 'Tìm hóa đơn của khách, chọn món trả lại hoặc đổi sang món khác. Kho, tiền hoàn và công nợ được tính tự động.',
        actions: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Chọn hóa đơn')),
              ButtonSegment(value: true, label: Text('Lịch sử')),
            ],
            selected: {showHistory},
            onSelectionChanged: (v) => setState(() => showHistory = v.single),
          ),
        ],
      ),
      if (!showHistory)
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: SearchBox(
                  controller: search,
                  hint: 'Số hóa đơn, tên hoặc số điện thoại khách',
                  onChanged: (_) {},
                  onSubmitted: (_) => load(),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: busy ? null : load,
                child: const Text('Tìm'),
              ),
            ],
          ),
        ),
      const SizedBox(height: Gap.md),
      BusyBar(busy),
      if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
      if (!showHistory)
        rows.isEmpty && !busy
            ? const EmptyState(
                icon: Icons.assignment_return_outlined,
                title: 'Không có hóa đơn nào còn hàng để trả',
                message: 'Hóa đơn đã trả hết hoặc đã hủy sẽ không hiện ở đây.',
              )
            : SectionCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        title: Text(
                          '${rows[i]['code']} · ${vnd(intOf(rows[i]['total']))}',
                        ),
                        subtitle: Text(
                          '${rows[i]['customer_name'] ?? ''} · ${dayText(rows[i]['issued_at'])}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open('${rows[i]['id']}'),
                      ),
                    ],
                  ],
                ),
              )
      else
        history.isEmpty
            ? const EmptyState(
                icon: Icons.history,
                title: 'Chưa có phiếu đổi trả',
              )
            : AppTable(
                columns: const [
                  'Phiếu',
                  'Hóa đơn gốc',
                  'Khách',
                  'Loại',
                  'Giá trị',
                  'Lý do',
                  'Thời gian',
                ],
                rightAligned: const {4},
                rows: [
                  for (final h in history)
                    [
                      '${h['code']}',
                      '${h['original_code'] ?? ''}',
                      '${h['customer_name'] ?? ''}',
                      h['void_original'] == 1
                          ? 'Hủy hóa đơn'
                          : h['kind'] == 'exchange'
                          ? 'Đổi hàng'
                          : 'Trả hàng',
                      vnd(intOf(h['total'])),
                      '${h['reason'] ?? ''}',
                      dayText(h['issued_at']),
                    ],
                ],
              ),
    ],
  );
}

class _Replacement {
  _Replacement(this.row, this.quantity, this.source);
  final Map<String, Object?> row;
  int quantity;
  String? source;
}

/// Hộp thoại chọn món trả/đổi, xem tính toán rồi xác nhận.
class ReturnFlowDialog extends StatefulWidget {
  const ReturnFlowDialog({
    super.key,
    required this.client,
    required this.documentId,
    this.voidMode = false,
    this.canVoid = false,
  });
  final OpsClient client;
  final String documentId;
  final bool voidMode, canVoid;
  @override
  State<ReturnFlowDialog> createState() => _ReturnFlowDialogState();
}

class _ReturnFlowDialogState extends State<ReturnFlowDialog> {
  Map<String, Object?>? doc;
  List<Map<String, Object?>> lines = [];
  final quantities = <String, int>{};
  final replacements = <_Replacement>[];
  final reason = TextEditingController();
  final received = TextEditingController();
  final customer = CustomerChoice();
  String method = 'cash', error = '';
  bool busy = false, loading = true, receivedTouched = false;
  late bool voidMode = widget.voidMode;
  Map<String, Object?>? quote;
  Timer? timer;
  final requestId = const Uuid().v7();
  int ticket = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    reason.dispose();
    received.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final data = await widget.client.get('/web/returns', {
        'id': widget.documentId,
      });
      doc = Map<String, Object?>.from(data['document'] as Map);
      lines = rowsOf(data, 'lines');
      if (doc!['cancelled'] == 1) throw StateError('Chứng từ này đã hủy.');
      if (voidMode) setVoid(true);
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void setVoid(bool on) {
    voidMode = on;
    quantities.clear();
    if (on) {
      replacements.clear();
      for (final l in lines) {
        final rest = intOf(l['remaining']);
        if (rest > 0) quantities['${l['id']}'] = rest;
      }
    }
    changed();
  }

  void changed() {
    timer?.cancel();
    quote = null;
    if (mounted) setState(() {});
    timer = Timer(const Duration(milliseconds: 400), requote);
  }

  Map<String, Object?> payload({bool preview = false}) => {
    'id': requestId,
    'original_id': widget.documentId,
    'items': [
      for (final e in quantities.entries)
        if (e.value > 0) {'line_id': e.key, 'quantity': e.value},
    ],
    'replacements': [
      for (final r in replacements)
        {
          'variant_id': '${r.row['id']}',
          'quantity': r.quantity,
          'source_line_id': r.source,
        },
    ],
    'reason': reason.text.trim().isEmpty ? 'Đổi trả' : reason.text.trim(),
    'received': preview && !receivedTouched ? 0 : parseVnd(received.text),
    'method': method,
    'void_original': voidMode,
    if (customer.id == null && customer.name.trim().isNotEmpty) ...{
      'customer_name': customer.name.trim(),
      'phone': customer.phone.trim(),
    },
  };

  Future<void> requote() async {
    final mine = ++ticket;
    if (quantities.values.every((q) => q <= 0)) return;
    try {
      var data = await widget.client.post('/web/returns', {
        ...payload(preview: true),
        'quote': true,
      });
      var q = Map<String, Object?>.from(data['quote'] as Map);
      if (!receivedTouched && intOf(q['cash_due']) > 0) {
        received.text = '${q['cash_due']}';
        data = await widget.client.post('/web/returns', {
          ...payload(),
          'quote': true,
        });
        q = Map<String, Object?>.from(data['quote'] as Map);
      }
      if (!mounted || mine != ticket) return;
      setState(() {
        quote = q;
        error = '';
      });
    } catch (e) {
      if (mounted && mine == ticket) setState(() => error = friendlyError(e));
    }
  }

  Future<void> submit() async {
    if (reason.text.trim().isEmpty) {
      setState(() => error = 'Nhập lý do đổi/trả.');
      return;
    }
    final q = quote;
    if (q == null) {
      setState(() => error = 'Chọn món trả và chờ tính toán xong.');
      return;
    }
    if (!await confirmAction(
      context,
      title: voidMode ? 'Hủy hóa đơn?' : 'Xác nhận đổi/trả?',
      message: voidMode
          ? 'Hóa đơn bị hủy và hàng được nhập lại kho. Không thể hoàn tác.'
          : 'Phiếu đổi/trả được ghi vào sổ kho và công nợ. Không thể sửa sau khi lưu.',
      confirm: voidMode ? 'Hủy hóa đơn' : 'Lưu phiếu',
      danger: voidMode,
    )) {
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await widget.client.post('/web/returns', {
        ...payload(),
        'expected_cash_due': q['cash_due'],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addReplacement() async {
    final row = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chọn hàng đổi sang'),
        content: SizedBox(
          width: 520,
          child: ProductPicker(
            client: widget.client,
            maxHeight: 360,
            onPick: (r) => Navigator.pop(context, r),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
    if (row == null) return;
    final existing = replacements.where(
      (r) => r.row['id'] == row['id'] && r.source == null,
    );
    if (existing.isNotEmpty) {
      existing.first.quantity++;
    } else {
      replacements.add(_Replacement(row, 1, null));
    }
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final selected = [
      for (final l in lines)
        if ((quantities['${l['id']}'] ?? 0) > 0) l,
    ];
    return OpsDialog(
      title: voidMode
          ? 'Hủy hóa đơn ${doc?['code'] ?? ''}'
          : 'Đổi/trả hóa đơn ${doc?['code'] ?? ''}',
      width: 720,
      busy: busy || loading,
      error: error,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Đóng'),
        ),
        FilledButton(
          style: voidMode
              ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
              : null,
          onPressed: busy || q == null ? null : submit,
          child: Text(voidMode ? 'Hủy hóa đơn' : 'Lưu phiếu'),
        ),
      ],
      child: doc == null
          ? const SizedBox(height: 80)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.canVoid && doc!['type'] == 'HD')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hủy cả hóa đơn'),
                    subtitle: const Text(
                      'Nhận lại toàn bộ hàng còn lại và hủy hóa đơn.',
                    ),
                    value: voidMode,
                    onChanged: busy ? null : (v) => setState(() => setVoid(v)),
                  ),
                const Text(
                  'Món khách trả lại',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final l in lines)
                  if (intOf(l['remaining']) > 0)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${l['name']} · ${l['size']}/${l['color']}'),
                      subtitle: Text(
                        'Đã mua ${l['quantity']} · đã trả ${l['returned']} · giá ${vnd(intOf(l['unit_price']))}',
                      ),
                      trailing: voidMode
                          ? Text('${quantities['${l['id']}'] ?? 0}')
                          : _QuantityStepper(
                              value: quantities['${l['id']}'] ?? 0,
                              max: intOf(l['remaining']),
                              onChanged: (v) {
                                quantities['${l['id']}'] = v;
                                changed();
                              },
                            ),
                    ),
                if (!voidMode) ...[
                  const Divider(),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Hàng đổi sang (nếu có)',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: busy ? null : addReplacement,
                        icon: const Icon(Icons.add),
                        label: const Text('Thêm hàng đổi'),
                      ),
                    ],
                  ),
                  for (final r in replacements)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${r.row['name']} · ${r.row['size']}/${r.row['color']}',
                          ),
                          subtitle: Text(vnd(intOf(r.row['price']))),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _QuantityStepper(
                                value: r.quantity,
                                max: 1000,
                                min: 1,
                                onChanged: (v) {
                                  r.quantity = v;
                                  changed();
                                },
                              ),
                              IconButton(
                                tooltip: 'Bỏ',
                                onPressed: () {
                                  replacements.remove(r);
                                  changed();
                                },
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                        ),
                        if (selected.isNotEmpty)
                          DropdownButtonFormField<String?>(
                            initialValue: r.source,
                            decoration: const InputDecoration(
                              labelText: 'Đổi cho món nào (cùng sản phẩm khác size: tính theo giá đã mua)',
                              isDense: true,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text(
                                  'Mua thêm, tính theo giá bán hiện tại',
                                ),
                              ),
                              for (final l in selected)
                                DropdownMenuItem(
                                  value: '${l['id']}',
                                  child: Text(
                                    '${l['name']} ${l['size']}/${l['color']}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              r.source = v;
                              changed();
                            },
                          ),
                        const SizedBox(height: 8),
                      ],
                    ),
                ],
                const Divider(),
                TextField(
                  controller: reason,
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Lý do đổi/trả (bắt buộc)',
                  ),
                ),
                if (doc!['customer_id'] == null)
                  CustomerPicker(
                    client: widget.client,
                    choice: customer,
                    onChanged: changed,
                  ),
                if (q != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        KeyValue(
                          'Giá trị hàng trả lại',
                          vnd(intOf(q['returned_value'])),
                        ),
                        if (intOf(q['replacement_value']) > 0)
                          KeyValue(
                            'Giá trị hàng đổi sang',
                            vnd(intOf(q['replacement_value'])),
                          ),
                        if (intOf(q['debt_offset']) > 0)
                          KeyValue(
                            'Trừ vào công nợ cũ',
                            vnd(intOf(q['debt_offset'])),
                          ),
                        if (intOf(q['refund']) > 0)
                          KeyValue(
                            'Hoàn tiền cho khách',
                            vnd(intOf(q['refund'])),
                            bold: true,
                          ),
                        if (intOf(q['cash_due']) > 0)
                          KeyValue(
                            'Khách cần trả thêm',
                            vnd(intOf(q['cash_due'])),
                            bold: true,
                          ),
                        if (intOf(q['new_debt']) > 0)
                          KeyValue(
                            'Ghi nợ mới',
                            vnd(intOf(q['new_debt'])),
                            bold: true,
                          ),
                        if (intOf(q['cash_due']) == 0 &&
                            intOf(q['refund']) == 0)
                          const KeyValue(
                            'Chênh lệch',
                            'Không phải thu/hoàn tiền',
                          ),
                      ],
                    ),
                  ),
                  if (intOf(q['cash_due']) > 0 || intOf(q['refund']) > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (intOf(q['cash_due']) > 0)
                            Expanded(
                              child: MoneyField(
                                controller: received,
                                label: 'Khách trả thêm',
                                onChanged: (_) {
                                  receivedTouched = true;
                                  changed();
                                },
                              ),
                            ),
                          if (intOf(q['cash_due']) > 0)
                            const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: method,
                              decoration: const InputDecoration(
                                labelText: 'Hình thức',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'cash',
                                  child: Text('Tiền mặt'),
                                ),
                                DropdownMenuItem(
                                  value: 'bank',
                                  child: Text('Chuyển khoản'),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => method = v ?? 'cash'),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.value,
    required this.max,
    required this.onChanged,
    this.min = 0,
  });
  final int value, max, min;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        onPressed: value > min ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      SizedBox(
        width: 26,
        child: Text(
          '$value',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      IconButton(
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}
