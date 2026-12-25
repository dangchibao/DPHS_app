import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';
import 'web_slips.dart';

/// Giữ hàng cho khách: tạo phiếu giữ, giao hàng (chuyển thành hóa đơn), giải phóng.
class WebReservationsPage extends StatefulWidget {
  const WebReservationsPage({
    super.key,
    required this.api,
    required this.canSell,
    required this.onDeliver,
  });
  final CloudApi api;
  final bool canSell;
  final ValueChanged<String> onDeliver;
  @override
  State<WebReservationsPage> createState() => _WebReservationsPageState();
}

class _WebReservationsPageState extends State<WebReservationsPage>
    with WebResultList<WebReservationsPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/reservations';
  bool activeOnly = false;
  @override
  Map<String, String> get filters => {if (activeOnly) 'active': '1'};

  Future<void> create() async {
    final saved = await showDialog<Map<String, Object?>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReserveDialog(client: client),
    );
    if (!mounted) return;
    if (saved == null) return refreshPage();
    // Mở phiếu vừa lưu để in cho khách giữ.
    await open(
      '${saved['document_id']}',
      notice: 'Đã giữ hàng. In phiếu cho khách nếu cần.',
    );
    if (mounted) await load();
  }

  Future<void> open(String id, {String notice = ''}) => showDialog<void>(
    context: context,
    builder: (_) => _ReservationDialog(client: client, id: id, notice: notice),
  );

  Future<void> release(Map<String, Object?> row) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OrderEventDialog(
        client: client,
        operation: WebOperation.release,
        documentId: '${row['id']}',
        title: 'Giải phóng · ${DocumentRef(row['code']).summary}',
      ),
    );
    if (!mounted || done == false) return;
    if (done == true) toast(context, 'Đã giải phóng hàng giữ.');
    await refreshPage();
  }

  @override
  Widget build(BuildContext context) {
    final shown = rows;
    return PageBody(
      children: [
        PageHeader(
          title: 'Giữ hàng cho khách',
          subtitle: 'Hàng được giữ không bán cho người khác cho đến hạn. Khi khách đến lấy, bấm Giao hàng để lập hóa đơn. Bấm vào phiếu để xem hàng và in.',
          actions: [
            if (widget.canSell)
              FilledButton.icon(
                onPressed: busy ? null : create,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Giữ hàng mới'),
              ),
          ],
        ),
        SearchBox(
          controller: search,
          hint: 'Tìm mã phiếu, tên khách hoặc điện thoại',
          onChanged: searchChanged,
          onSubmitted: (_) => load(),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Đang giữ'),
            selected: activeOnly,
            onSelected: (v) {
              activeOnly = v;
              load();
            },
          ),
        ),
        pager,
        BusyBar(busy),
        if (error.isNotEmpty) listError,
        if (shown.isEmpty && !busy && error.isEmpty)
          EmptyState(
            icon: Icons.bookmark_border,
            title: !activeOnly && search.text.trim().isEmpty && page == 1
                ? 'Chưa có phiếu giữ hàng'
                : 'Không có phiếu phù hợp',
          )
        else
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  OperationRow(
                    onTap: () => open('${shown[i]['id']}'),
                    title: Text(
                      '${DocumentRef(shown[i]['code']).title} · ${shown[i]['customer_name']}',
                    ),
                    subtitle: Text(
                      '${DocumentRef(shown[i]['code']).recognized ? '${DocumentRef(shown[i]['code']).context}\n' : ''}Báo giá ${vnd(intOf(shown[i]['total']))} · hạn ${dayText(shown[i]['expires_at'])}'
                      '${shown[i]['own'] == 1 ? '' : ' · lập trên máy khác'}',
                    ),
                    trailing: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(
                          _state(shown[i]['state']).$1,
                          tone: _state(shown[i]['state']).$2,
                        ),
                        if (shown[i]['state'] == 'active' &&
                            shown[i]['own'] == 1) ...[
                          if (widget.canSell)
                            FilledButton(
                              onPressed: () =>
                                  widget.onDeliver('${shown[i]['id']}'),
                              child: const Text('Giao hàng'),
                            ),
                          OutlinedButton(
                            onPressed: () => release(shown[i]),
                            child: const Text('Giải phóng'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

(String, Tone) _state(Object? state) => switch (state) {
  'active' => ('Đang giữ', Tone.info),
  'delivered' => ('Đã giao', Tone.success),
  'released' => ('Đã giải phóng', Tone.neutral),
  _ => ('Hết hạn', Tone.warning),
};

/// Hàng, hạn và ghi chú của một phiếu giữ, in được cho khách.
class _ReservationDialog extends StatefulWidget {
  const _ReservationDialog({
    required this.client,
    required this.id,
    this.notice = '',
  });
  final OpsClient client;
  final String id, notice;
  @override
  State<_ReservationDialog> createState() => _ReservationDialogState();
}

class _ReservationDialogState extends State<_ReservationDialog> {
  Map<String, Object?>? data;
  bool busy = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (e) {
      if (mounted) error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() => run(() async {
    final result = await widget.client.get('/web/reservations', {
      'id': widget.id,
    });
    final doc = result['document'];
    if (doc is! Map || doc['id'] != widget.id) throw const FormatException();
    data = result;
  });

  @override
  Widget build(BuildContext context) {
    final d = data;
    final doc = d == null
        ? const <String, Object?>{}
        : Map<String, Object?>.from(d['document'] as Map);
    final notes = '${doc['notes'] ?? ''}';
    return OpsDialog(
      title: d == null ? 'Phiếu giữ hàng' : DocumentRef(doc['code']).title,
      busy: busy,
      error: error,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        if (d == null && !busy)
          FilledButton(onPressed: load, child: const Text('Thử lại')),
        if (d != null)
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => run(
                    () => showSlip(context, widget.client, reservationSlip(d)),
                  ),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('In phiếu giữ'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.notice.isNotEmpty)
            InlineMessage(widget.notice, tone: Tone.success),
          if (d == null)
            const SizedBox(height: 60)
          else ...[
            DocumentIdentity(DocumentRef(doc['code'])),
            const SizedBox(height: 8),
            StatusPill(_state(doc['state']).$1, tone: _state(doc['state']).$2),
            const SizedBox(height: 8),
            KeyValue('Khách hàng', '${doc['customer_name'] ?? ''}'),
            if ('${doc['customer_phone'] ?? ''}'.isNotEmpty)
              KeyValue('Điện thoại', '${doc['customer_phone']}'),
            KeyValue('Giữ đến', dayText(doc['expires_at'])),
            if (notes.isNotEmpty) KeyValue('Ghi chú', notes),
            const Divider(),
            for (final l in rowsOf(d, 'lines'))
              OperationRow(
                title: Text('${l['name']} · ${l['size']}/${l['color']}'),
                subtitle: Text(
                  '${vnd(intOf(l['unit_price']))} × ${l['quantity']}',
                ),
                trailing: Text(
                  vnd(intOf(l['unit_price']) * intOf(l['quantity'])),
                ),
              ),
            const Divider(),
            KeyValue('Báo giá', vnd(intOf(doc['total'])), bold: true),
          ],
        ],
      ),
    );
  }
}

class _ReserveLine {
  _ReserveLine(this.row);
  final Map<String, Object?> row;
  int quantity = 1;
  int get free =>
      intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
}

class _ReserveDialog extends StatefulWidget {
  const _ReserveDialog({required this.client});
  final OpsClient client;
  @override
  State<_ReserveDialog> createState() => _ReserveDialogState();
}

class _ReserveDialogState extends State<_ReserveDialog> {
  final lines = <_ReserveLine>[];
  final customer = CustomerChoice();
  final notes = TextEditingController();
  final requestId = const Uuid().v7();
  final submission = PendingSubmission(WebOperation.hold);
  bool scanning = false;
  double hours = 24;
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  void addSize(Map<String, Object?> row) {
    if (busy || submission.pending) return;
    final existing = lines.where((l) => l.row['id'] == row['id']).firstOrNull;
    final free =
        intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
    setState(() {
      if ((existing?.quantity ?? 0) >= free ||
          (existing != null && existing.quantity >= existing.free)) {
        error = "Size ${row['size']} không còn đủ hàng để giữ thêm.";
      } else if (existing != null) {
        error = '';
        existing.quantity++;
      } else if (lines.length >= 20) {
        error = 'Mỗi phiếu giữ tối đa 20 mặt hàng.';
      } else {
        error = '';
        lines.add(_ReserveLine(row));
      }
    });
  }

  Future<void> save() async {
    if (busy || scanning) return;
    if (lines.isEmpty) {
      setState(() => error = 'Chọn hàng cần giữ.');
      return;
    }
    if (customer.isEmpty) {
      setState(() => error = 'Chọn hoặc nhập tên khách.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await submission.post(widget.client, {
        'id': requestId,
        'hours': hours,
        'notes': notes.text.trim(),
        if (customer.id != null) 'customer_id': customer.id,
        if (customer.id == null) ...{
          'customer_name': customer.name.trim(),
          'phone': customer.phone.trim(),
        },
        'items': [
          for (final l in lines)
            {'variant_id': '${l.row['id']}', 'quantity': l.quantity},
        ],
      });
      if (mounted) Navigator.pop(context, result);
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
  Widget build(BuildContext context) => OpsDialog(
    title: 'Giữ hàng cho khách',
    width: 640,
    busy: busy,
    unconfirmed: submission.pending,
    retry: submission.conflict ? null : save,
    error: error,
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy || scanning ? null : save,
        child: const Text('Giữ hàng'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CustomerPicker(
          client: widget.client,
          choice: customer,
          required: true,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 12),
        ProductPicker(
          client: widget.client,
          maxHeight: 180,
          mode: SizePickMode.count,
          inCart: {for (final l in lines) "${l.row['id']}": l.quantity},
          onScanning: (v) => setState(() => scanning = v),
          onPick: addSize,
        ),
        for (final l in lines)
          OperationRow(
            title: Text(
              "${l.row['name']} · ${l.row['size']}/${l.row['color']}",
            ),
            subtitle: Text(
              "${vnd(intOf(l.row['price']))} · Có thể giữ ${l.free}",
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                QuantityStepper(
                  name: '${l.row['name']} · ${l.row['size']}/${l.row['color']}',
                  value: l.quantity,
                  max: l.free,
                  onChanged: (v) => setState(() {
                    l.quantity = v;
                    error = '';
                  }),
                ),
                IconButton(
                  tooltip: 'Bỏ dòng',
                  onPressed: () => setState(() {
                    lines.remove(l);
                    error = '';
                  }),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        DropdownButtonFormField<double>(
          initialValue: hours,
          decoration: const InputDecoration(labelText: 'Giữ trong'),
          items: const [
            DropdownMenuItem(value: 4, child: Text('4 giờ')),
            DropdownMenuItem(value: 24, child: Text('1 ngày')),
            DropdownMenuItem(value: 72, child: Text('3 ngày')),
            DropdownMenuItem(value: 168, child: Text('7 ngày')),
            DropdownMenuItem(value: 720, child: Text('30 ngày')),
          ],
          onChanged: (v) => setState(() => hours = v ?? 24),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: notes,
          maxLength: 1000,
          decoration: const InputDecoration(labelText: 'Ghi chú (tùy chọn)'),
        ),
      ],
    ),
  );
}
