import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';

/// Đổi/trả hàng và hủy hóa đơn trên Web.
class WebReturnsPage extends StatefulWidget {
  const WebReturnsPage({super.key, required this.api, required this.canVoid});
  final CloudApi api;
  final bool canVoid;
  @override
  State<WebReturnsPage> createState() => _WebReturnsPageState();
}

class _WebReturnsPageState extends State<WebReturnsPage>
    with WebResultList<WebReturnsPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/returns';
  bool showHistory = false;
  @override
  Map<String, String> get filters => {if (showHistory) 'history': '1'};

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
    if (!mounted || done == false) return;
    if (done == true) toast(context, 'Đã lưu phiếu và cập nhật kho.');
    await refreshPage();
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
            onSelectionChanged: (v) {
              showHistory = v.single;
              search.clear();
              load();
            },
          ),
        ],
      ),
      SectionCard(
        child: Row(
          children: [
            Expanded(
              child: SearchBox(
                controller: search,
                hint: 'Số phiếu, tên hoặc điện thoại',
                onChanged: searchChanged,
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
      pager,
      BusyBar(busy),
      if (error.isNotEmpty) listError,
      if (!busy && error.isEmpty && !showHistory)
        rows.isEmpty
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
                          '${DocumentRef(rows[i]['code']).title} · ${vnd(intOf(rows[i]['total']))}',
                        ),
                        subtitle: Text(
                          [
                            rows[i]['customer_name'] ?? 'Khách lẻ',
                            dayText(rows[i]['issued_at']),
                            if (DocumentRef(rows[i]['code']).recognized)
                              DocumentRef(rows[i]['code']).location,
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open('${rows[i]['id']}'),
                      ),
                    ],
                  ],
                ),
              )
      else if (!busy && error.isEmpty)
        rows.isEmpty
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
                  for (final h in rows)
                    [
                      DocumentRef(h['code']).summary,
                      DocumentRef(h['original_code']).summary,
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
  bool busy = false, loading = true, cancelled = false, conflict = false;
  late bool voidMode = widget.voidMode;
  Map<String, Object?>? quote;
  Timer? timer;
  final requestId = const Uuid().v7();
  int ticket = 0;
  bool quoting = false, amountEdited = false;
  Map<String, Object?>? retryBody;
  int get due => intOf(quote?['cash_due']);
  int get tender => due > 0 ? parseVnd(received.text) : 0;
  bool get invalidTender =>
      due > 0 &&
      ((received.text.isNotEmpty &&
              int.tryParse(received.text.replaceAll('.', '')) == null) ||
          tender > due);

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
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final data = await widget.client.get('/web/returns', {
        'id': widget.documentId,
      });
      if (!mounted) return;
      final source = Map<String, Object?>.from(data['document'] as Map);
      if (source['cancelled'] == 1) {
        cancelled = true;
        error = 'Chứng từ này đã hủy.';
        return;
      }
      if (source['id'] != widget.documentId) throw const FormatException();
      lines = rowsOf(data, 'lines');
      doc = source;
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
    final mine = ++ticket;
    for (final r in replacements) {
      if (r.source != null && (quantities[r.source] ?? 0) == 0) r.source = null;
    }
    error = '';
    quoting = quantities.values.any((v) => v > 0);
    if (!quoting) {
      amountEdited = false;
      received.clear();
    }
    setState(() {});
    if (quoting) {
      timer = Timer(const Duration(milliseconds: 400), () => requote(mine));
    }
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
    'received': preview ? 0 : tender,
    if (customer.id != null) 'customer_id': customer.id,
    'method': method,
    'void_original': voidMode,
    if (customer.id == null && customer.name.trim().isNotEmpty) ...{
      'customer_name': customer.name.trim(),
      'phone': customer.phone.trim(),
    },
  };

  // Giá và công nợ cũ do máy chủ tính. Số khách đưa chỉ phân bổ phần
  // chênh lệch thành tiền thu và nợ mới, không cần gửi lại sau mỗi phím.
  static const settlementFields = [
    'returned_value',
    'replacement_value',
    'debt_offset',
    'cash_due',
    'refund',
    'received',
    'new_debt',
    'total',
  ];

  Future<void> requote(int mine) async {
    try {
      final data = await widget.client.post('/web/returns', {
        ...payload(preview: true),
        'quote': true,
      });
      if (!mounted || mine != ticket) return;
      final result = Map<String, Object?>.from(data['quote'] as Map);
      if (settlementFields.any((key) => result[key] is! int)) {
        throw const FormatException();
      }
      quote = result;
      if (due <= 0) {
        amountEdited = false;
        received.clear();
      } else if (!amountEdited) {
        received.text = groupedVnd(due);
      }
    } catch (e) {
      if (mounted && mine == ticket) error = friendlyError(e);
    } finally {
      if (mounted && mine == ticket) setState(() => quoting = false);
    }
  }

  Future<void> submit() async {
    if (busy || quoting || invalidTender) return;
    if (retryBody != null) return send(retryBody!);
    if (reason.text.trim().isEmpty) {
      setState(() => error = 'Nhập lý do đổi/trả.');
      return;
    }
    final q = quote;
    if (q == null) {
      setState(() => error = 'Chọn món trả và chờ tính toán xong.');
      return;
    }
    final debt = due > 0 ? due - tender : 0;
    if (debt > 0 && doc!['customer_id'] == null && customer.isEmpty) {
      setState(() => error = 'Chọn khách hàng hoặc nhập tên khách để ghi nợ.');
      return;
    }
    final body = {
      ...payload(),
      'expected_cash_due': due,
      'expected_settlement': {...q, 'received': tender, 'new_debt': debt},
    };
    final summary = [
      if (voidMode) 'Nhập lại hàng và hủy hóa đơn.',
      if (intOf(q['debt_offset']) > 0)
        'Trừ nợ cũ ${vnd(intOf(q['debt_offset']))}.',
      if (intOf(q['refund']) > 0) 'Hoàn khách ${vnd(intOf(q['refund']))}.',
      if (tender > 0) 'Thu thêm ${vnd(tender)}.',
      if (debt > 0)
        'Ghi nợ ${doc!['customer_name'] ?? customer.name} ${vnd(debt)}.',
      if (due == 0 && intOf(q['refund']) == 0) 'Không thu hoặc hoàn tiền.',
      'Không thể sửa sau khi lưu.',
    ];
    if (!await confirmAction(
      context,
      title: voidMode ? 'Hủy hóa đơn?' : 'Xác nhận đổi/trả?',
      message: summary.join(' '),
      confirm: voidMode ? 'Hủy hóa đơn' : 'Xác nhận đổi trả',
      danger: voidMode,
    )) {
      return;
    }
    if (mounted && !busy) await send(body);
  }

  Future<void> send(Map<String, Object?> body) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await widget.client.post('/web/returns', body);
      final code = result['code'], actual = result['settlement'];
      final expected = body['expected_settlement'] as Map;
      if (result['document_id'] != body['id'] ||
          code is! String ||
          code.trim().isEmpty ||
          actual is! Map ||
          settlementFields.any(
            (key) => actual[key] is! int || actual[key] != expected[key],
          )) {
        throw const FormatException();
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (e is CloudError &&
          e.status >= 400 &&
          e.status < 500 &&
          e.status != 429 &&
          e.status != 408 &&
          e.code != 'INVALID_RESPONSE' &&
          e.code != 'RETURN_CONFLICT') {
        retryBody = null;
        if (e.code == 'RETURN_CHANGED') changed();
        error = friendlyError(e);
      } else {
        retryBody = body;
        if (e is CloudError && e.code == 'RETURN_CONFLICT') {
          conflict = true;
          error = e.message;
        } else {
          error = 'Chưa xác nhận được phiếu. Kiểm tra lịch sử hoặc thử lại cùng phiếu.';
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addReplacement() async {
    final row = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chọn hàng đổi sang'),
        insetPadding: const EdgeInsets.all(12),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: ProductPicker(
              client: widget.client,
              maxHeight: 360,
              onPick: (r) {
                if (ModalRoute.of(context)?.isCurrent == true) {
                  Navigator.pop(context, r);
                }
              },
            ),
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
    if (row == null || !mounted) return;
    final matches = lines
        .where(
          (l) =>
              row['product_id'] != null &&
              l['product_id'] == row['product_id'] &&
              (quantities[l['id']] ?? 0) > 0,
        )
        .toList();
    final source = matches.length == 1 ? matches.single['id'] as String : null;
    final existing = replacements.where(
      (r) => r.row['id'] == row['id'] && r.source == source,
    );
    if (existing.isNotEmpty) {
      existing.first.quantity++;
    } else {
      replacements.add(_Replacement(row, 1, source));
    }
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final ref = DocumentRef(doc?['code']);
    final selected = [
      for (final l in lines)
        if ((quantities['${l['id']}'] ?? 0) > 0) l,
    ];
    return OpsDialog(
      title: voidMode ? 'Hủy hóa đơn ${ref.number}' : 'Đổi/trả · ${ref.title}',
      width: 720,
      busy: busy || loading,
      unconfirmed: busy || retryBody != null,
      retry: conflict ? null : submit,
      error: error,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Đóng'),
        ),
        if (doc == null && !loading && !cancelled)
          FilledButton(onPressed: load, child: const Text('Thử lại'))
        else if (doc != null)
          FilledButton(
            style: voidMode
                ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
                : null,
            onPressed: busy || q == null || invalidTender ? null : submit,
            child: Text(voidMode ? 'Hủy hóa đơn' : 'Xác nhận đổi trả'),
          ),
      ],
      child: IgnorePointer(
        ignoring: busy || retryBody != null,
        child: ExcludeFocus(
          excluding: busy || retryBody != null,
          child: doc == null
              ? const SizedBox(height: 80)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (ref.recognized) DocumentIdentity(ref),
                    if (widget.canVoid && doc!['type'] == 'HD')
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Hủy cả hóa đơn'),
                        subtitle: const Text(
                          'Nhận lại toàn bộ hàng còn lại và hủy hóa đơn.',
                        ),
                        value: voidMode,
                        onChanged: busy
                            ? null
                            : (v) => setState(() => setVoid(v)),
                      ),
                    const Text(
                      'Món khách trả lại',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    for (final l in lines)
                      if (intOf(l['remaining']) > 0)
                        OperationRow(
                          title: Text(
                            '${l['name']} · ${l['size']}/${l['color']}',
                          ),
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
                            OperationRow(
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
                                key: ValueKey((r, r.source)),
                                initialValue: r.source,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Cách tính giá đổi',
                                  isDense: true,
                                ),
                                items: [
                                  const DropdownMenuItem(
                                    value: null,
                                    child: Text(
                                      'Theo giá bán hiện tại',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  for (final l in selected.where(
                                    (l) =>
                                        l['product_id'] != null &&
                                        l['product_id'] == r.row['product_id'],
                                  ))
                                    DropdownMenuItem(
                                      value: '${l['id']}',
                                      child: Text(
                                        'Giá đã mua · ${l['size']}/${l['color']}',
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
                        onChanged: () => setState(() => error = ''),
                      ),
                    if (quoting) const Text('Đang tính chênh lệch…'),
                    if (!quoting && q == null && selected.isNotEmpty)
                      TextButton(
                        onPressed: changed,
                        child: const Text('Tính lại chênh lệch'),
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
                            if (due > tender && !invalidTender)
                              KeyValue(
                                'Ghi nợ mới',
                                vnd(due - tender),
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
                                    onChanged: (_) => setState(() {
                                      amountEdited = true;
                                      error = '';
                                    }),
                                  ),
                                ),
                              if (intOf(q['cash_due']) > 0)
                                const SizedBox(width: 12),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: method,
                                  isExpanded: true,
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
                      if (invalidTender)
                        const InlineMessage(
                          'Tiền nhận vượt chênh lệch cần thu.',
                          tone: Tone.danger,
                        ),
                    ],
                  ],
                ),
        ),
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
