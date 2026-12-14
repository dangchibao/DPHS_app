import 'package:material_ui/material_ui.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_debts_page.dart';
import 'web_invoice_pdf.dart';
import 'web_ops_widgets.dart';
import 'web_returns_page.dart';

/// Danh sách hóa đơn, xem chi tiết, thu nợ, đổi trả và hủy.
class WebInvoicesPage extends StatefulWidget {
  const WebInvoicesPage({
    super.key,
    required this.api,
    required this.canCollect,
    required this.canReturn,
    required this.canVoid,
  });
  final CloudApi api;
  final bool canCollect, canReturn, canVoid;
  @override
  State<WebInvoicesPage> createState() => _WebInvoicesPageState();
}

class _WebInvoicesPageState extends State<WebInvoicesPage> {
  late final client = OpsClient(widget.api);
  final search = TextEditingController();
  List<Map<String, Object?>> rows = [];
  bool busy = false;
  String error = '';
  DateTime? day;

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
      final data = await client.get('/web/invoices', {
        'search': search.text.trim(),
        if (day != null) 'day': day!.toIso8601String().substring(0, 10),
      });
      if (mounted) setState(() => rows = rowsOf(data));
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: day ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => day = DateTime.utc(picked.year, picked.month, picked.day));
      load();
    }
  }

  Future<void> detail(String id) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _InvoiceDialog(
        client: client,
        id: id,
        canCollect: widget.canCollect,
        canReturn: widget.canReturn,
        canVoid: widget.canVoid,
      ),
    );
    if (mounted) load();
  }

  Widget badge(Map<String, Object?> r) {
    if (r['cancelled'] == 1) {
      return const StatusPill('Đã hủy', tone: Tone.neutral);
    }
    if (r['type'] == 'DT') {
      return StatusPill(
        r['kind'] == 'exchange' ? 'Đổi hàng' : 'Trả hàng',
        tone: Tone.info,
      );
    }
    final debt = intOf(r['total']) - intOf(r['paid']);
    return debt > 0
        ? StatusPill('Nợ ${vnd(debt)}', tone: Tone.warning)
        : const StatusPill('Đã thanh toán', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Hóa đơn',
        subtitle: 'Tra cứu hóa đơn đã bán và phiếu đổi trả.',
        actions: [
          OutlinedButton.icon(
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
            label: const Text('Tải lại'),
          ),
        ],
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
                hint: 'Số hóa đơn, tên hoặc số điện thoại khách',
                onChanged: (_) {},
                onSubmitted: (_) => load(),
              ),
            ),
            OutlinedButton(
              onPressed: busy ? null : load,
              child: const Text('Tìm'),
            ),
            OutlinedButton.icon(
              onPressed: pickDay,
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
              label: Text(
                day == null
                    ? 'Chọn ngày'
                    : '${day!.day.toString().padLeft(2, '0')}/${day!.month.toString().padLeft(2, '0')}/${day!.year}',
              ),
            ),
            if (day != null)
              TextButton(
                onPressed: () {
                  setState(() => day = null);
                  load();
                },
                child: const Text('Bỏ lọc ngày'),
              ),
          ],
        ),
      ),
      const SizedBox(height: Gap.md),
      BusyBar(busy),
      if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
      if (rows.isEmpty && !busy && error.isEmpty)
        const EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'Không có hóa đơn',
          message: 'Đổi từ khóa hoặc ngày để tìm lại.',
        )
      else
        SectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                OperationRow(
                  title: Text('${rows[i]['code']}'),
                  subtitle: Text(
                    '${rows[i]['customer_name'] ?? 'Khách lẻ'} · ${dayText(rows[i]['issued_at'])}',
                  ),
                  trailing: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 6,
                    children: [
                      badge(rows[i]),
                      const SizedBox(width: 12),
                      Text(
                        vnd(intOf(rows[i]['total'])),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  onTap: () => detail('${rows[i]['id']}'),
                ),
              ],
            ],
          ),
        ),
    ],
  );
}

class _InvoiceDialog extends StatefulWidget {
  const _InvoiceDialog({
    required this.client,
    required this.id,
    required this.canCollect,
    required this.canReturn,
    required this.canVoid,
  });
  final OpsClient client;
  final String id;
  final bool canCollect, canReturn, canVoid;
  @override
  State<_InvoiceDialog> createState() => _InvoiceDialogState();
}

class _InvoiceDialogState extends State<_InvoiceDialog> {
  Map<String, Object?>? data;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await widget.client.get('/web/invoices', {
        'id': widget.id,
      });
      if (mounted) setState(() => data = result);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) {
      return OpsDialog(
        title: 'Hóa đơn',
        busy: error.isEmpty,
        error: error,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
        child: const SizedBox(height: 60),
      );
    }
    final doc = Map<String, Object?>.from(d['document'] as Map);
    final lines = rowsOf(d, 'lines'),
        payments = rowsOf(d, 'payments'),
        events = rowsOf(d, 'events');
    final outstanding = intOf(d['outstanding']);
    final cancelled = events.any((e) => e['type'] == 'CANCELLED');
    final isSale = doc['type'] == 'HD';
    return OpsDialog(
      title: '${doc['code']}',
      width: 640,
      error: error,
      actions: [
        OutlinedButton.icon(
          onPressed: () => showWebInvoicePdf(context, d),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('In / PDF'),
        ),
        if (widget.canCollect && outstanding > 0 && doc['customer_id'] != null)
          OutlinedButton(
            onPressed: () async {
              await showCollectDialog(
                context,
                widget.client,
                '${doc['customer_id']}',
                '${doc['customer_name']}',
                onlyDocument: widget.id,
              );
              await load();
            },
            child: const Text('Thu nợ'),
          ),
        if (widget.canReturn && !cancelled)
          OutlinedButton(
            onPressed: () async {
              final done = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => ReturnFlowDialog(
                  client: widget.client,
                  documentId: widget.id,
                  canVoid: widget.canVoid,
                ),
              );
              if (done == true) await load();
            },
            child: const Text('Đổi/trả'),
          ),
        if (widget.canVoid && isSale && !cancelled)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () async {
              final done = await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => ReturnFlowDialog(
                  client: widget.client,
                  documentId: widget.id,
                  voidMode: true,
                  canVoid: true,
                ),
              );
              if (done == true) await load();
            },
            child: const Text('Hủy hóa đơn'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cancelled)
            const InlineMessage('Hóa đơn này đã bị hủy.', tone: Tone.warning),
          KeyValue('Thời gian', dayText(doc['issued_at'])),
          KeyValue('Khách hàng', '${doc['customer_name'] ?? 'Khách lẻ'}'),
          if ('${doc['customer_phone'] ?? ''}'.isNotEmpty)
            KeyValue('Điện thoại', '${doc['customer_phone']}'),
          KeyValue('Nhân viên', '${doc['user_name'] ?? ''}'),
          const Divider(),
          for (final l in lines)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${l['name']} · ${l['size']}/${l['color']}'),
              subtitle: Text(
                '${vnd(intOf(l['unit_price']))} × ${l['quantity']}'
                '${intOf(l['discount']) > 0 ? ' · giảm ${vnd(intOf(l['discount']))}' : ''}',
              ),
              trailing: Text(
                vnd(
                  intOf(l['unit_price']) * intOf(l['quantity']) -
                      intOf(l['discount']),
                ),
              ),
            ),
          const Divider(),
          KeyValue('Tổng cộng', vnd(intOf(doc['total'])), bold: true),
          for (final p in payments)
            KeyValue(
              '${p['direction'] == 'refund' ? 'Hoàn' : 'Thu'} ${p['method'] == 'bank' ? 'chuyển khoản' : 'tiền mặt'} · ${dayText(p['created_at'])}',
              vnd(intOf(p['amount'])),
            ),
          if (outstanding > 0) KeyValue('Còn nợ', vnd(outstanding), bold: true),
          for (final e in events)
            KeyValue(
              e['type'] == 'CANCELLED' ? 'Đã hủy' : '${e['type']}',
              '${e['reason'] ?? ''}',
            ),
        ],
      ),
    );
  }
}
