import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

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

class _WebReservationsPageState extends State<WebReservationsPage> {
  late final client = OpsClient(widget.api);
  List<Map<String, Object?>> rows = [];
  bool busy = false;
  String error = '';
  String query = '';
  bool activeOnly = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/reservations');
      if (mounted) setState(() => rows = rowsOf(data));
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> create() async {
    final saved = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReserveDialog(client: client),
    );
    if (saved != null && mounted) {
      toast(
        context,
        saved.isEmpty
            ? 'Đã giữ hàng cho khách.'
            : 'Đã tạo phiếu giữ hàng ${DocumentRef(saved).number}.',
      );
      load();
    }
  }

  Future<void> release(Map<String, Object?> row) async {
    final reason = TextEditingController();
    var problem = '', saving = false;
    final done = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => OpsDialog(
          title: 'Giải phóng · ${DocumentRef(row['code']).summary}',
          width: 420,
          busy: saving,
          error: problem,
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (reason.text.trim().isEmpty) {
                        setLocal(() => problem = 'Nhập lý do giải phóng.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        problem = '';
                      });
                      try {
                        await client.post('/web/reservations', {
                          'action': 'release',
                          'id': row['id'],
                          'reason': reason.text.trim(),
                        });
                        if (context.mounted) Navigator.pop(context, true);
                      } catch (e) {
                        setLocal(() {
                          saving = false;
                          problem = friendlyError(e);
                        });
                      }
                    },
              child: const Text('Giải phóng hàng'),
            ),
          ],
          child: TextField(
            controller: reason,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Lý do (khách không lấy, nhập nhầm...)',
            ),
          ),
        ),
      ),
    );
    reason.dispose();
    if (done == true && mounted) {
      toast(context, 'Đã giải phóng hàng giữ.');
      load();
    }
  }

  (String, Tone) state(String s) => switch (s) {
    'active' => ('Đang giữ', Tone.info),
    'delivered' => ('Đã giao', Tone.success),
    'released' => ('Đã giải phóng', Tone.neutral),
    _ => ('Hết hạn', Tone.warning),
  };

  @override
  Widget build(BuildContext context) {
    final shown = rows
        .where(
          (r) =>
              (!activeOnly || r['state'] == 'active') &&
              (DocumentRef.isNumberQuery(query)
                  ? DocumentRef(r['code']).matchesNumber(query)
                  : foldVi('${r['code']} ${r['customer_name']}')
                        .contains(foldVi(query))),
        )
        .toList();
    return PageBody(
      children: [
        PageHeader(
          title: 'Giữ hàng cho khách',
          subtitle: 'Hàng được giữ không bán cho người khác cho đến hạn. Khi khách đến lấy, bấm Giao hàng để lập hóa đơn.',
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
          hint: 'Tìm mã phiếu hoặc tên khách',
          onChanged: (v) => setState(() => query = v.trim()),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Đang giữ'),
            selected: activeOnly,
            onSelected: (v) => setState(() => activeOnly = v),
          ),
        ),
        BusyBar(busy),
        if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
        if (shown.isEmpty && !busy && error.isEmpty)
          EmptyState(
            icon: Icons.bookmark_border,
            title: rows.isEmpty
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
                          state('${shown[i]['state']}').$1,
                          tone: state('${shown[i]['state']}').$2,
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

class _ReserveLine {
  _ReserveLine(this.row);
  final Map<String, Object?> row;
  int quantity = 1;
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
  double hours = 24;
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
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
      if (mounted) Navigator.pop(context, result['code']?.toString() ?? '');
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
        onPressed: busy ? null : save,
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
          onPick: (r) {
            final i = lines.indexWhere((l) => l.row['id'] == r['id']);
            setState(() {
              if (i >= 0) {
                lines[i].quantity++;
              } else {
                lines.add(_ReserveLine(r));
              }
            });
          },
        ),
        for (final l in lines)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${l.row['name']} · ${l.row['size']}/${l.row['color']}',
            ),
            subtitle: Text(vnd(intOf(l.row['price']))),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: l.quantity > 1
                      ? () => setState(() => l.quantity--)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('${l.quantity}'),
                IconButton(
                  onPressed: () => setState(() => l.quantity++),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                IconButton(
                  onPressed: () => setState(() => lines.remove(l)),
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
