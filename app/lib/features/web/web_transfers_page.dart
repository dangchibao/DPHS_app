import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_slips.dart';

bool _cancelled(Map<String, Object?> row) => row['cancelled'] == 1;

/// Số thực nhận theo từng size, `null` khi bên nhận chưa xác nhận hoặc phiếu đã hủy.
Map<String, int>? _received(Map<String, Object?> row) =>
    row['received_counts'] == null || _cancelled(row)
    ? null
    : {
        for (final c in slipItems(row['received_counts']))
          '${c['variant_id']}': intOf(c['quantity']),
      };

String _itemText(Map<String, Object?> i) =>
    '${i['name']} · ${i['size']}/${i['color']}';

/// Ngày, người và lý do hủy của một phiếu đã gửi.
String _cancelText(Map<String, Object?> row) =>
    'Đã hủy ${dayText(row['received_at'])} · ${row['receiver_name']}: ${row['receipt_reason']}';

/// Chuyển kho: gửi hàng từ quầy trình duyệt sang máy/quầy cửa hàng khác, nhận
/// hàng được gửi tới quầy (có đối chiếu số thực nhận) và hủy phiếu gửi nhầm.
class WebTransfersPage extends StatefulWidget {
  const WebTransfersPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebTransfersPage> createState() => _WebTransfersPageState();
}

class _WebTransfersPageState extends State<WebTransfersPage> {
  late final client = OpsClient(widget.api);
  List<Map<String, Object?>> targets = [], outgoing = [], incoming = [];
  bool busy = false, loaded = false, moreSent = false, moreInbox = false;
  int sentPage = 1, inboxPage = 1;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({int sent = 1, int inbox = 1}) async {
    if (busy) return;
    setState(() {
      busy = true;
      loaded = false;
      error = '';
      sentPage = sent;
      inboxPage = inbox;
      targets = [];
      outgoing = [];
      incoming = [];
      moreSent = moreInbox = false;
    });
    try {
      final data = await client.get('/web/transfers', {
        'waiting': '1',
        if (sent > 1) 'sent_page': '$sent',
        if (inbox > 1) 'inbox_page': '$inbox',
      });
      if (mounted) {
        setState(() {
          moreSent = data['more_outgoing'] == true;
          moreInbox = data['more_incoming'] == true;
          targets = rowsOf(data, 'targets');
          outgoing = rowsOf(data, 'outgoing');
          incoming = rowsOf(data, 'incoming');
          loaded = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SendDialog(client: client, targets: targets),
    );
    if (!mounted || done == false) return;
    if (done == true) {
      toast(
        context,
        'Đã gửi hàng. Bấm vào phiếu bên dưới để in phiếu giao kèm hàng.',
      );
    }
    await load(inbox: inboxPage);
  }

  Future<void> receive(Map<String, Object?> offer) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReceiveDialog(client: client, offer: offer),
    );
    if (!mounted || done == false) return;
    if (done == true) toast(context, 'Đã nhận hàng vào quầy trình duyệt.');
    await load(sent: sentPage, inbox: inboxPage);
    if (mounted && error.isEmpty && inboxPage > 1 && incoming.isEmpty) {
      await load(sent: sentPage, inbox: inboxPage - 1);
    }
  }

  Future<void> cancel(Map<String, Object?> row) async {
    final meta = documentMetadata(row), items = slipItems(row['items_json']);
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OrderEventDialog(
        client: client,
        operation: WebOperation.cancelTransfer,
        documentId: '${row['id']}',
        title: 'Hủy phiếu chuyển ${DocumentRef(row['code']).number}',
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KeyValue(
              'Nơi nhận',
              '${meta['target_store_code']} / ${meta['target_device_code']}',
            ),
            for (final i in items)
              KeyValue(_itemText(i), 'cộng lại ${i['quantity']}'),
            const SizedBox(height: 8),
            const InlineMessage(
              'Chỉ hủy khi hàng còn ở cửa hàng mình hoặc đã mang về. Hủy xong, nơi nhận không nhận được phiếu này nữa.',
              tone: Tone.warning,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || done == false) return;
    if (done == true) {
      toast(context, 'Đã hủy phiếu chuyển. Hàng đã cộng lại vào quầy.');
    }
    await load(sent: sentPage, inbox: inboxPage);
  }

  /// Phiếu giao kèm hàng. Bên nhận chưa xác nhận thì cột số nhận để trống.
  Future<void> printSlip(Map<String, Object?> d) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    final meta = documentMetadata(d), ref = DocumentRef(d['code']);
    try {
      await showSlip(
        context,
        client,
        transferSlip(
          code: ref.code,
          at: d['issued_at'],
          from: ref.recognized ? ref.location : 'Quầy Web',
          to: '${meta['target_store_code']} · Quầy ${meta['target_device_code']}',
          notes: '${meta['notes'] ?? ''}',
          items: slipItems(d['items_json']),
          received: _received(d),
          cancelled: _cancelled(d) ? _cancelText(d) : '',
        ),
      );
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = [
      for (final o in incoming)
        if (o['receipt_id'] == null) o,
    ];
    return PageBody(
      children: [
        PageHeader(
          title: 'Chuyển kho',
          subtitle: 'Gửi hàng từ quầy trình duyệt sang cửa hàng khác và nhận hàng gửi tới quầy. Gửi nhầm thì hủy được khi nơi nhận chưa xác nhận.',
          actions: [
            FilledButton.icon(
              onPressed: busy || targets.isEmpty ? null : send,
              icon: const Icon(Icons.local_shipping_outlined),
              label: const Text('Chuyển hàng đi'),
            ),
          ],
        ),
        BusyBar(busy),
        if (error.isNotEmpty)
          InlineMessage(
            error,
            tone: Tone.danger,
            action: TextButton(
              onPressed: () => load(sent: sentPage, inbox: inboxPage),
              child: const Text('Thử lại'),
            ),
          ),
        if (loaded && error.isEmpty) ...[
          if (targets.isEmpty)
            const InlineMessage(
              'Chưa có cửa hàng hoặc máy nhận nào được duyệt ở chi nhánh khác.',
              tone: Tone.warning,
            ),
          ResultPager(
            page: inboxPage,
            more: moreInbox,
            busy: busy,
            onPage: (p) => load(inbox: p, sent: sentPage),
          ),
          SectionCard(
            title: moreInbox || inboxPage > 1
                ? 'Hàng gửi tới quầy, chờ nhận'
                : 'Hàng gửi tới quầy, chờ nhận (${waiting.length})',
            child: waiting.isEmpty
                ? const EmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Không có hàng nào đang chờ nhận',
                  )
                : Column(
                    children: [
                      for (final o in waiting)
                        OperationRow(
                          title: Text(
                            '${DocumentRef(o['source_code']).title} · từ ${o['source_store_code']} / ${o['source_device_code']}',
                          ),
                          subtitle: Text(
                            '${slipItems(o['items_json']).map((i) => '${_itemText(i)}\u00a0×${i['quantity']}').join('; ')}\nGửi lúc ${dayText(o['dispatched_at'])}${'${o['notes']}'.isEmpty ? '' : ' · ${o['notes']}'}',
                          ),
                          trailing: FilledButton(
                            onPressed: busy ? null : () => receive(o),
                            child: const Text('Nhận hàng'),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: Gap.md),
          ResultPager(
            page: sentPage,
            more: moreSent,
            busy: busy,
            onPage: (p) => load(inbox: inboxPage, sent: p),
          ),
          SectionCard(
            title: 'Phiếu đã gửi, bấm vào phiếu để in',
            child: outgoing.isEmpty
                ? const EmptyState(
                    icon: Icons.local_shipping_outlined,
                    title: 'Chưa gửi phiếu nào',
                  )
                : Column(
                    children: [
                      for (var i = 0; i < outgoing.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _sentRow(outgoing[i]),
                      ],
                    ],
                  ),
          ),
        ],
      ],
    );
  }

  Widget _sentRow(Map<String, Object?> d) {
    final ref = DocumentRef(d['code']), meta = documentMetadata(d);
    final sent = slipItems(d['items_json']);
    final got = _received(d), canCancel = d['can_cancel'] == 1;
    final waiting = d['dispatched'] == 1;
    final short =
        got != null &&
        sent.any(
          (i) => (got['${i['variant_id']}'] ?? 0) != intOf(i['quantity']),
        );
    final (state, tone) = _cancelled(d)
        ? ('Đã hủy', Tone.neutral)
        : got == null
        ? (waiting ? 'Chờ nhận' : 'Chưa gửi', Tone.warning)
        : short
        ? ('Nhận thiếu', Tone.warning)
        : ('Đã nhận đủ', Tone.success);
    return OperationRow(
      onTap: () => printSlip(d),
      title: Text(
        '${ref.title} · tới ${meta['target_store_code']} / ${meta['target_device_code']}',
      ),
      subtitle: Text(
        [
          for (final i in sent)
            if (got == null)
              '${_itemText(i)}\u00a0×${i['quantity']}'
            else
              '${_itemText(i)} · ${_receiptText(intOf(i['quantity']), got['${i['variant_id']}'] ?? 0)}',
          [
            'Gửi lúc ${dayText(d['issued_at'])}',
            if (ref.recognized) ref.location,
            if ('${meta['notes'] ?? ''}'.isNotEmpty) meta['notes'],
          ].join(' · '),
          if (_cancelled(d))
            _cancelText(d)
          else if (got != null)
            [
              d['receiver_name'],
              d['receipt_reason'],
            ].whereType<String>().join(' · ')
          else if (!waiting && canCancel)
            'Phiếu chưa tới nơi nhận vì lúc gửi bị gián đoạn. Hủy phiếu này rồi lập lại.',
        ].join('\n'),
      ),
      trailing: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusPill(state, tone: tone),
          if (canCancel)
            OutlinedButton(
              onPressed: busy ? null : () => cancel(d),
              child: const Text('Hủy phiếu'),
            ),
        ],
      ),
    );
  }
}

String _receiptText(int sent, int received) {
  if (received < 0 || received > sent) return 'Nhập từ 0 đến $sent';
  return received == sent
      ? 'Nhận đủ $sent'
      : 'Nhận $received/$sent (thiếu ${sent - received})';
}

class _SendLine {
  _SendLine(this.row) : controller = TextEditingController(text: '1');
  final Map<String, Object?> row;
  final TextEditingController controller;
  int get quantity => int.tryParse(controller.text) ?? 0;
  int get free =>
      intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
}

class _SendDialog extends StatefulWidget {
  const _SendDialog({required this.client, required this.targets});
  final OpsClient client;
  final List<Map<String, Object?>> targets;
  @override
  State<_SendDialog> createState() => _SendDialogState();
}

class _SendDialogState extends State<_SendDialog> {
  final lines = <_SendLine>[];
  final reason = TextEditingController();
  final requestId = const Uuid().v7();
  final submission = PendingSubmission(WebOperation.send);
  bool scanning = false;
  String? targetDevice;
  bool busy = false;
  String error = '';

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
    final target = widget.targets
        .where((t) => t['device_id'] == targetDevice)
        .firstOrNull;
    if (target == null) {
      setState(() => error = 'Chọn nơi nhận.');
      return;
    }
    if (lines.isEmpty) {
      setState(() => error = 'Chọn ít nhất một mặt hàng.');
      return;
    }
    if (reason.text.trim().isEmpty) {
      setState(() => error = 'Nhập lý do chuyển.');
      return;
    }
    final bad = lines
        .where((l) => l.quantity < 1 || l.quantity > l.free)
        .firstOrNull;
    if (bad != null) {
      setState(
        () => error =
            '${_itemText(bad.row)}: số chuyển phải từ 1 đến ${bad.free} (tồn quầy có thể chuyển).',
      );
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await submission.post(widget.client, {
        'action': 'send',
        'id': requestId,
        'target_store_id': target['store_id'],
        'target_device_id': target['device_id'],
        'reason': reason.text.trim(),
        'items': [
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
  Widget build(BuildContext context) => OpsDialog(
    title: 'Chuyển hàng đi',
    width: 640,
    busy: busy,
    unconfirmed: submission.pending,
    retry: submission.conflict ? null : save,
    error: error,
    actions: [
      TextButton(
        onPressed: busy
            ? null
            : () => Navigator.pop(context, submission.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy || scanning || submission.stale ? null : save,
        child: const Text('Xác nhận chuyển kho'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InlineMessage(
          'Hàng được trừ khỏi quầy ngay khi gửi. Bên nhận đếm và xác nhận số thực nhận; chênh lệch được ghi lại.',
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: targetDevice,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nơi nhận'),
          items: [
            for (final t in widget.targets)
              DropdownMenuItem(
                value: '${t['device_id']}',
                child: Text(
                  '${t['store_name']} (${t['store_code']}) · ${t['device_name']} ${t['device_code']}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: busy ? null : (v) => setState(() => targetDevice = v),
        ),
        const SizedBox(height: 8),
        ProductPicker(
          client: widget.client,
          path: '/web/stock',
          mode: SizePickMode.transfer,
          inCart: {for (final l in lines) "${l.row['id']}": 1},
          onScanning: (v) => setState(() => scanning = v),
          maxHeight: 200,
          hint: 'Tìm sản phẩm cần chuyển',
          onPick: (r) {
            if (lines.any((l) => l.row['id'] == r['id'])) return;
            if (lines.length >= 20) {
              setState(() => error = 'Mỗi phiếu chuyển tối đa 20 mặt hàng.');
              return;
            }
            setState(() {
              error = '';
              lines.add(_SendLine(r));
            });
          },
        ),
        const SizedBox(height: 8),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text('${_itemText(l.row)}\nCó thể chuyển ${l.free}'),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: l.controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Số lượng',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ dòng',
                  onPressed: busy
                      ? null
                      : () {
                          setState(() => lines.remove(l));
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => l.controller.dispose(),
                          );
                        },
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: reason,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Lý do chuyển'),
        ),
      ],
    ),
  );
}

class _ReceiveDialog extends StatefulWidget {
  const _ReceiveDialog({required this.client, required this.offer});
  final OpsClient client;
  final Map<String, Object?> offer;
  @override
  State<_ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends State<_ReceiveDialog> {
  late final items = slipItems(widget.offer['items_json']);
  late final controllers = {
    for (final i in items)
      '${i['variant_id']}': TextEditingController(text: '${i['quantity']}'),
  };
  final reason = TextEditingController();
  final requestId = const Uuid().v7();
  final submission = PendingSubmission(WebOperation.receive);
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    reason.dispose();
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  int count(Map<String, Object?> i) =>
      int.tryParse(controllers['${i['variant_id']}']!.text) ?? -1;

  bool get differs => items.any((i) => count(i) != intOf(i['quantity']));

  Future<void> save() async {
    if (busy) return;
    for (final i in items) {
      final n = count(i);
      if (n < 0 || n > intOf(i['quantity'])) {
        setState(
          () => error =
              '${_itemText(i)}: số nhận phải từ 0 đến ${i['quantity']}.',
        );
        return;
      }
    }
    final note = reason.text.trim();
    if (differs &&
        (note.isEmpty ||
            RegExp(
              r'^(nhận\s+)?đủ[.!]?$',
              caseSensitive: false,
              unicode: true,
            ).hasMatch(note))) {
      setState(() => error = 'Ghi rõ lý do nhận thiếu hàng.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await submission.post(widget.client, {
        'action': 'receive',
        'id': requestId,
        'offer_id': widget.offer['id'],
        'reason': note.isEmpty ? 'Nhận đủ' : note,
        'counts': {for (final i in items) '${i['variant_id']}': count(i)},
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
  Widget build(BuildContext context) => OpsDialog(
    title: 'Nhận hàng · ${DocumentRef(widget.offer['source_code']).summary}',
    width: 560,
    busy: busy,
    unconfirmed: submission.pending,
    retry: submission.conflict ? null : save,
    error: error,
    actions: [
      TextButton(
        onPressed: busy
            ? null
            : () => Navigator.pop(context, submission.closed),
        child: const Text('Đóng'),
      ),
      FilledButton(
        onPressed: busy || submission.stale ? null : save,
        child: const Text('Xác nhận số thực nhận'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InlineMessage(
          'Đếm hàng thực tế và nhập số nhận được cho từng món (có thể bằng 0). Hàng nhận được cộng vào quầy trình duyệt.',
        ),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_itemText(i)}\n${_receiptText(intOf(i['quantity']), count(i))}',
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    enabled: !busy,
                    controller: controllers['${i['variant_id']}'],
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Thực nhận',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (differs)
          const InlineMessage(
            'Số nhận khác số gửi. Ghi rõ lý do chênh lệch bên dưới.',
            tone: Tone.warning,
          ),
        const SizedBox(height: 8),
        TextField(
          controller: reason,
          maxLength: 200,
          enabled: !busy,
          decoration: InputDecoration(
            hintText: differs ? 'Ví dụ: kiện hàng thiếu 1 áo' : 'Nhận đủ',
            labelText: differs
                ? 'Lý do nhận thiếu (bắt buộc)'
                : 'Ghi chú nhận hàng',
          ),
        ),
      ],
    ),
  );
}
