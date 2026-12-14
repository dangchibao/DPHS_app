import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

/// Công nợ khách hàng: xem ai còn nợ, thu tiền theo từng hóa đơn.
class WebDebtsPage extends StatefulWidget {
  const WebDebtsPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebDebtsPage> createState() => _WebDebtsPageState();
}

class _WebDebtsPageState extends State<WebDebtsPage> {
  late final client = OpsClient(widget.api);
  List<Map<String, Object?>> rows = [];
  bool busy = false;
  String error = '', filter = '';
  bool lateOnly = false;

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
      final data = await client.get('/web/debts');
      if (mounted) setState(() => rows = rowsOf(data));
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 7))
        .toIso8601String()
        .substring(0, 10);
    bool late(Map<String, Object?> r) =>
        '${r['due_date'] ?? ''}'.isNotEmpty &&
        '${r['due_date']}'.compareTo(today) < 0;
    final shown = rows
        .where(
          (r) =>
              (!lateOnly || late(r)) &&
              foldVi('${r['name']} ${r['phone']}').contains(foldVi(filter)),
        )
        .toList();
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
              label: lateOnly ? 'Dư nợ của khách quá hạn' : 'Tổng khách còn nợ',
              value: vnd(total),
              icon: Icons.account_balance_wallet_outlined,
              tone: Tone.warning,
              hint: '${shown.length} khách',
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        SectionCard(
          child: SearchBox(
            hint: 'Tìm theo tên hoặc số điện thoại',
            onChanged: (v) => setState(() => filter = v.trim()),
          ),
        ),
        const SizedBox(height: Gap.md),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Khách có nợ quá hạn'),
            selected: lateOnly,
            onSelected: (v) => setState(() => lateOnly = v),
          ),
        ),
        BusyBar(busy),
        if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
        if (shown.isEmpty && !busy && error.isEmpty)
          EmptyState(
            icon: Icons.check_circle_outline,
            title: rows.isEmpty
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
                      if (mounted) load();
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

/// Hộp thoại thu nợ: liệt kê hóa đơn còn nợ của khách, chọn một và nhập số thu.
Future<void> showCollectDialog(
  BuildContext context,
  OpsClient client,
  String customerId,
  String name, {
  String? onlyDocument,
}) => showDialog<void>(
  context: context,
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
  List<Map<String, Object?>> docs = [];
  String? selected;
  String method = 'cash', error = '';
  bool busy = true;
  final amount = TextEditingController();
  String requestId = const Uuid().v7();
  String done = '';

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
    setState(() => busy = true);
    try {
      final data = await widget.client.get('/web/debts', {
        'customer_id': widget.customerId,
      });
      docs = [
        for (final d in rowsOf(data))
          if (widget.onlyDocument == null || d['id'] == widget.onlyDocument) d,
      ];
      selected = docs.firstOrNull?['id'] as String?;
      amount.text = docs.isEmpty ? '' : '${docs.first['outstanding']}';
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> collect() async {
    final value = parseVnd(amount.text);
    if (selected == null || value <= 0) {
      setState(() => error = 'Chọn hóa đơn và nhập số tiền thu.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await widget.client.post('/web/debts', {
        'id': requestId,
        'document_id': selected,
        'amount': value,
        'method': method,
      });
      requestId = const Uuid().v7();
      done =
          'Đã thu ${vnd(value)}. Hóa đơn còn nợ ${vnd(intOf(result['remaining']))}.';
      await load();
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = docs.where((d) => d['id'] == selected).firstOrNull;
    return OpsDialog(
      title: 'Thu nợ · ${widget.name}',
      busy: busy,
      error: error,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: busy || current == null ? null : collect,
          child: const Text('Thu tiền'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (done.isNotEmpty) InlineMessage(done, tone: Tone.success),
          if (docs.isEmpty && !busy)
            const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'Khách không còn nợ',
            ),
          for (final d in docs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                selected == d['id']
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: AppColors.primary,
              ),
              onTap: () => setState(() {
                selected = '${d['id']}';
                amount.text = '${d['outstanding']}';
              }),
              title: Text(
                '${d['code']} · còn nợ ${vnd(intOf(d['outstanding']))}',
              ),
              subtitle: Text(
                'Tổng ${vnd(intOf(d['total']))} · ${dayText(d['issued_at'])}'
                '${'${d['due_date'] ?? ''}'.isEmpty ? '' : ' · hạn ${formatDate(d['due_date'])}'}',
              ),
            ),
          if (current != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: MoneyField(
                    controller: amount,
                    label: 'Số tiền thu',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: method,
                    decoration: const InputDecoration(labelText: 'Hình thức'),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
                      DropdownMenuItem(
                        value: 'bank',
                        child: Text('Chuyển khoản'),
                      ),
                    ],
                    onChanged: (v) => setState(() => method = v ?? 'cash'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
