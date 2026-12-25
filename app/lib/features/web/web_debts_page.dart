import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';
import 'web_slips.dart';

/// Công nợ khách hàng: xem ai còn nợ, thu từng hóa đơn hoặc thu gộp.
class WebDebtsPage extends StatefulWidget {
  const WebDebtsPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebDebtsPage> createState() => _WebDebtsPageState();
}

class _WebDebtsPageState extends State<WebDebtsPage>
    with WebResultList<WebDebtsPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/debts';
  bool lateOnly = false;
  @override
  Map<String, String> get filters => {if (lateOnly) 'late': '1'};

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 7))
        .toIso8601String()
        .substring(0, 10);
    final shown = rows;
    final total = shown.fold<int>(0, (n, r) => n + intOf(r['debt']));
    return PageBody(
      children: [
        PageHeader(
          title: 'Công nợ khách hàng',
          subtitle: 'Bấm vào khách để xem hóa đơn còn nợ và thu tiền.',
          actions: [
            OutlinedButton.icon(
              onPressed: busy ? null : load,
              icon: const Icon(Icons.refresh),
              label: const Text('Tải lại'),
            ),
          ],
        ),
        KpiGrid(
          children: [
            KpiCard(
              label: lateOnly
                  ? 'Dư nợ của khách quá hạn'
                  : 'Dư nợ đang hiển thị',
              value: vnd(total),
              icon: Icons.account_balance_wallet_outlined,
              tone: Tone.warning,
              hint: '${shown.length} khách trên trang này',
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        SectionCard(
          child: SearchBox(
            hint: 'Tìm theo tên hoặc số điện thoại',
            controller: search,
            onChanged: searchChanged,
            onSubmitted: (_) => load(),
          ),
        ),
        const SizedBox(height: Gap.md),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Khách có nợ quá hạn'),
            selected: lateOnly,
            onSelected: (v) {
              lateOnly = v;
              load();
            },
          ),
        ),
        pager,
        BusyBar(busy),
        if (error.isNotEmpty) listError,
        if (shown.isEmpty && !busy && error.isEmpty)
          EmptyState(
            icon: Icons.check_circle_outline,
            title: search.text.trim().isEmpty && !lateOnly
                ? 'Không có khách nào còn nợ'
                : 'Không có khách phù hợp',
          )
        else
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  OperationRow(
                    title: Text('${shown[i]['name']}'),
                    subtitle: Text(
                      [
                        '${shown[i]['phone']}',
                        if ('${shown[i]['due_date'] ?? ''}'.isNotEmpty)
                          'hạn ${formatDate(shown[i]['due_date'])}',
                      ].where((e) => e.isNotEmpty).join(' · '),
                    ),
                    trailing: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 6,
                      children: [
                        if ('${shown[i]['due_date'] ?? ''}'.isNotEmpty &&
                            '${shown[i]['due_date']}'.compareTo(today) < 0)
                          const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: StatusPill('Quá hạn', tone: Tone.danger),
                          ),
                        Text(
                          vnd(intOf(shown[i]['debt'])),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    onTap: () async {
                      await showCollectDialog(
                        context,
                        client,
                        '${shown[i]['id']}',
                        '${shown[i]['name']}',
                      );
                      if (mounted) await refreshPage();
                    },
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Hộp thoại thu nợ: chọn một hóa đơn, hoặc thu gộp khi khách nợ nhiều hóa đơn.
Future<void> showCollectDialog(
  BuildContext context,
  OpsClient client,
  String customerId,
  String name, {
  String? onlyDocument,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _CollectDialog(
    client: client,
    customerId: customerId,
    name: name,
    onlyDocument: onlyDocument,
  ),
);

class _CollectDialog extends StatefulWidget {
  const _CollectDialog({
    required this.client,
    required this.customerId,
    required this.name,
    this.onlyDocument,
  });
  final OpsClient client;
  final String customerId, name;
  final String? onlyDocument;
  @override
  State<_CollectDialog> createState() => _CollectDialogState();
}

class _CollectDialogState extends State<_CollectDialog> {
  /// Mã giả của lựa chọn thu gộp, trừ hóa đơn cũ trước.
  static const combined = '';
  List<Map<String, Object?>> docs = [];
  String? selected;
  Map<String, Object?>? receipt;
  String method = 'cash', error = '';
  bool busy = true, failed = false;
  final amount = TextEditingController();
  Map<String, Object?>? pending;
  bool conflict = false;
  String done = '';

  int get owed => docs.fold(0, (n, d) => n + intOf(d['outstanding']));
  int get balance => selected == combined
      ? owed
      : intOf(
          docs.where((d) => d['id'] == selected).firstOrNull?['outstanding'],
        );

  /// Phần trừ vào từng hóa đơn, theo đúng thứ tự máy chủ chia.
  List<(Map<String, Object?>, int)> split(int value) {
    final parts = <(Map<String, Object?>, int)>[];
    for (final d in docs) {
      if (value <= 0) break;
      final part = min(value, intOf(d['outstanding']));
      parts.add((d, part));
      value -= part;
    }
    return parts;
  }

  void select(String id) => setState(() {
    selected = id;
    amount.text = groupedVnd(balance);
    error = '';
  });

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      failed = false;
      error = '';
    });
    try {
      final data = await widget.client.get('/web/debts', {
        'customer_id': widget.customerId,
      });
      if (!mounted) return;
      docs = [
        for (final d in rowsOf(data))
          if (widget.onlyDocument == null || d['id'] == widget.onlyDocument) d,
      ];
      // Tải lại thì giữ hóa đơn đang chọn nếu còn nợ.
      if (!docs.any((d) => d['id'] == selected)) {
        selected = docs.length > 1
            ? combined
            : docs.firstOrNull?['id'] as String?;
      }
      amount.text = docs.isEmpty ? '' : groupedVnd(balance);
    } catch (e) {
      error = friendlyError(e);
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> collect() async {
    if (busy || done.isNotEmpty || conflict) return;
    final value = parseVnd(amount.text);
    if (value <= 0 || value > balance) {
      setState(() => error = 'Nhập số tiền lớn hơn 0 và không vượt số còn nợ.');
      return;
    }
    final body =
        pending ??
        Map<String, Object?>.unmodifiable({
          'id': const Uuid().v7(),
          if (selected == combined)
            'customer_id': widget.customerId
          else
            'document_id': selected,
          'expected_debt': balance,
          'amount': value,
          'method': method,
        });
    setState(() {
      busy = true;
      error = '';
      pending = body;
    });
    try {
      final result = await widget.client.post('/web/debts', body);
      if (!mounted) return;
      final remaining = result['remaining'];
      if (result['ok'] != true ||
          remaining is! int ||
          remaining < 0 ||
          body.keys.any(
            (key) => key != 'expected_debt' && result[key] != body[key],
          )) {
        throw const FormatException();
      }
      done =
          'Đã thu ${vnd(value)} qua ${method == 'cash' ? 'tiền mặt' : 'chuyển khoản'}. Còn nợ ${vnd(remaining)}.';
      if (rowsOf(result, 'lines').isNotEmpty) receipt = result;
      pending = null;
    } catch (e) {
      if (!mounted) return;
      if (e is CloudError && e.code == 'DEBT_CHANGED') {
        // Máy chủ chưa ghi khoản nào. Hiện công nợ mới để người thu nhập lại.
        pending = null;
        await load();
        if (mounted && error.isEmpty) {
          error = docs.isEmpty
              ? 'Khoản nợ này vừa được thu xong ở nơi khác. Không thu thêm tiền của khách.'
              : 'Công nợ của khách vừa thay đổi. Kiểm tra lại số tiền rồi thu.';
        }
      } else if (e is CloudError && e.code == 'COLLECTION_CONFLICT') {
        conflict = true;
        error = 'Thông tin khoản thu không khớp. Mở lịch sử thanh toán để kiểm tra trước khi thu tiếp.';
      } else if (e is CloudError &&
          e.status >= 400 &&
          e.status < 500 &&
          e.status != 408 &&
          e.status != 429 &&
          e.code != 'INVALID_RESPONSE') {
        if (e.status == 409 || e.status == 401 || e.status == 403) {
          conflict = true;
        }
        if (!conflict) pending = null;
        error = friendlyError(e);
      } else {
        error =
            'Chưa xác nhận được khoản thu ${vnd(value)}. Không thu lại tiền của khách. Thử lại tại đây hoặc đối chiếu lịch sử thanh toán trước khi đóng.';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> printReceipt() async {
    final r = receipt!;
    try {
      await showSlip(
        context,
        widget.client,
        collectionSlip(
          customer: '${r['customer_name'] ?? widget.name}',
          phone: '${r['customer_phone'] ?? ''}',
          at: r['created_at'],
          method: r['method'],
          collector: '${r['user_name'] ?? ''}',
          lines: rowsOf(r, 'lines'),
          remaining: r['document_id'] == null ? intOf(r['remaining']) : null,
        ),
      );
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  Widget choice(String id, String title, String subtitle, {bool log = false}) {
    final locked = busy || pending != null || done.isNotEmpty;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        selected == id
            ? Icons.radio_button_checked
            : Icons.radio_button_unchecked,
        color: AppColors.primary,
      ),
      onTap: locked ? null : () => select(id),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: log
          ? IconButton(
              tooltip: 'Lịch sử thu',
              onPressed: busy
                  ? null
                  : () => showPaymentHistory(context, widget.client, id),
              icon: const Icon(Icons.history),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = docs.where((d) => d['id'] == selected).firstOrNull;
    final locked = busy || pending != null || done.isNotEmpty;
    final value = parseVnd(amount.text);
    final over = value > balance, chosen = docs.isNotEmpty && selected != null;
    final parts = selected == combined && !over
        ? split(value)
        : const <(Map<String, Object?>, int)>[];
    return OpsDialog(
      title: 'Thu nợ · ${widget.name}',
      unconfirmed: pending != null,
      retry: conflict ? null : collect,
      retryLabel: 'Thử lại cùng khoản thu',
      busy: busy,
      error: error,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        if (failed)
          FilledButton(
            onPressed: busy ? null : load,
            child: const Text('Thử lại'),
          ),
        if (receipt != null)
          FilledButton.icon(
            onPressed: printReceipt,
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('In phiếu thu'),
          ),
        if (done.isEmpty && !conflict && chosen)
          FilledButton(
            onPressed: busy || value <= 0 || over ? null : collect,
            child: const Text('Thu tiền'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (done.isNotEmpty) InlineMessage(done, tone: Tone.success),
          if (done.isNotEmpty && current != null) ...[
            const SizedBox(height: 8),
            Text(DocumentRef(current['code']).summary),
          ],
          if (receipt != null && selected == combined)
            for (final l in rowsOf(receipt!, 'lines'))
              KeyValue(
                '${DocumentRef(l['code']).title} · trừ ${vnd(intOf(l['amount']))}',
                intOf(l['remaining']) == 0
                    ? 'hết nợ'
                    : 'còn ${vnd(intOf(l['remaining']))}',
              ),
          if (docs.isEmpty && !busy && error.isEmpty)
            EmptyState(
              icon: Icons.check_circle_outline,
              title: widget.onlyDocument == null
                  ? 'Khách không còn nợ'
                  : 'Chứng từ này không còn nợ',
            ),
          if (done.isEmpty) ...[
            if (docs.length > 1)
              choice(
                combined,
                'Thu gộp · còn nợ ${vnd(owed)}',
                '${docs.length} hóa đơn, trừ hóa đơn cũ trước',
              ),
            for (final d in docs)
              choice(
                '${d['id']}',
                '${DocumentRef(d['code']).title} · còn nợ ${vnd(intOf(d['outstanding']))}',
                'Tổng ${vnd(intOf(d['total']))} · ${dayText(d['issued_at'])}'
                    '${DocumentRef(d['code']).recognized ? ' · ${DocumentRef(d['code']).location}' : ''}'
                    '${'${d['due_date'] ?? ''}'.isEmpty ? '' : ' · hạn ${formatDate(d['due_date'])}'}',
                log: true,
              ),
          ],
          if (chosen && done.isEmpty) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, box) {
                final input = MoneyField(
                  controller: amount,
                  enabled: !locked,
                  label: 'Số tiền thu',
                  onChanged: (_) => setState(() {
                    error = '';
                  }),
                );
                final payment = DropdownButtonFormField<String>(
                  initialValue: method,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Hình thức'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
                    DropdownMenuItem(
                      value: 'bank',
                      child: Text('Chuyển khoản'),
                    ),
                  ],
                  onChanged: locked
                      ? null
                      : (v) => setState(() => method = v ?? 'cash'),
                );
                if (box.maxWidth < 420) {
                  return Column(
                    children: [input, const SizedBox(height: 12), payment],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: input),
                    const SizedBox(width: 12),
                    Expanded(child: payment),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            if (over)
              InlineMessage(
                'Số tiền vượt mức còn nợ ${vnd(balance)}.',
                tone: Tone.warning,
              )
            else if (pending == null) ...[
              for (final (d, part) in parts)
                KeyValue(
                  '${DocumentRef(d['code']).title} · trừ ${vnd(part)}',
                  part == intOf(d['outstanding'])
                      ? 'hết nợ'
                      : 'còn ${vnd(intOf(d['outstanding']) - part)}',
                ),
              KeyValue('Còn nợ sau thu', vnd(balance - value), bold: true),
            ],
          ],
        ],
      ),
    );
  }
}

/// Mọi lần thu, hoàn và giảm nợ của một chứng từ, in lại được phiếu thu.
Future<void> showPaymentHistory(
  BuildContext context,
  OpsClient client,
  String documentId,
) => showDialog<void>(
  context: context,
  builder: (_) => _PaymentHistoryDialog(client: client, id: documentId),
);

class _PaymentHistoryDialog extends StatefulWidget {
  const _PaymentHistoryDialog({required this.client, required this.id});
  final OpsClient client;
  final String id;
  @override
  State<_PaymentHistoryDialog> createState() => _PaymentHistoryDialogState();
}

class _PaymentHistoryDialogState extends State<_PaymentHistoryDialog> {
  Map<String, Object?>? doc;
  List<Map<String, Object?>> entries = [];
  bool busy = true;
  String error = '';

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
      final data = await widget.client.get('/web/debts', {
        'document_id': widget.id,
      });
      final found = data['document'];
      if (found is! Map || found['id'] != widget.id) {
        throw const FormatException();
      }
      if (!mounted) return;
      doc = Map<String, Object?>.from(found);
      entries = [
        ...rowsOf(data, 'payments'),
        for (final c in rowsOf(data, 'credits')) {...c, 'direction': 'credit'},
      ]..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    } catch (e) {
      if (mounted) error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> printReceipt(Map<String, Object?> payment) async {
    final d = doc!;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await showSlip(
        context,
        widget.client,
        collectionSlip(
          customer: '${d['customer_name'] ?? 'Khách lẻ'}',
          phone: '${d['customer_phone'] ?? ''}',
          at: payment['created_at'],
          method: payment['method'],
          collector: '${payment['user_name'] ?? ''}',
          lines: [
            {...payment, 'code': d['code']},
          ],
        ),
      );
    } catch (e) {
      if (mounted) error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String title(Map<String, Object?> e) => switch (e['direction']) {
    'credit' => 'Giảm nợ do ${DocumentRef(e['code']).title.toLowerCase()}',
    'refund' => e['method'] == 'bank' ? 'Hoàn chuyển khoản' : 'Hoàn tiền mặt',
    _ => e['method'] == 'bank' ? 'Thu chuyển khoản' : 'Thu tiền mặt',
  };

  @override
  Widget build(BuildContext context) {
    final d = doc;
    return OpsDialog(
      title: 'Lịch sử thu',
      busy: busy,
      error: error,
      actions: [
        if (d == null && !busy)
          FilledButton(onPressed: load, child: const Text('Thử lại')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
      child: d == null
          ? const SizedBox(height: 60)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DocumentIdentity(DocumentRef(d['code'])),
                KeyValue('Khách hàng', '${d['customer_name'] ?? 'Khách lẻ'}'),
                KeyValue('Tổng tiền', vnd(intOf(d['total']))),
                const Divider(),
                if (entries.isEmpty)
                  const Text('Chưa có lần thu nào cho chứng từ này.'),
                for (final e in entries)
                  OperationRow(
                    title: Text(title(e)),
                    subtitle: Text(
                      [
                        dayText(e['created_at']),
                        '${e['user_name'] ?? ''}',
                        '${e['note'] ?? ''}',
                      ].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    trailing: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${e['direction'] == 'refund' ? '-' : ''}${vnd(intOf(e['amount']))}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        if (e['direction'] == 'receive')
                          IconButton(
                            tooltip: 'In phiếu thu',
                            onPressed: busy ? null : () => printReceipt(e),
                            icon: const Icon(Icons.print_outlined),
                          ),
                      ],
                    ),
                  ),
                const Divider(),
                KeyValue('Còn nợ', vnd(intOf(d['outstanding'])), bold: true),
              ],
            ),
    );
  }
}
