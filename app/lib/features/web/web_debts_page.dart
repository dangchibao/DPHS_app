import 'dart:async';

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
  bool lateOnly = false, hasMore = false;
  Timer? debounce;
  int ticket = 0;

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void search(String value) {
    filter = value.trim();
    ticket++;
    debounce?.cancel();
    setState(() {
      rows = [];
      busy = true;
      hasMore = false;
      error = '';
    });
    debounce = Timer(const Duration(milliseconds: 300), load);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    debounce?.cancel();
    final mine = ++ticket;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/debts', {
        if (filter.isNotEmpty) 'search': filter,
        if (lateOnly) 'late': '1',
      });
      if (mounted && mine == ticket) {
        setState(() {
          rows = rowsOf(data);
          hasMore = data['has_more'] == true;
        });
      }
    } catch (e) {
      if (mounted && mine == ticket) setState(() => error = friendlyError(e));
    } finally {
      if (mounted && mine == ticket) setState(() => busy = false);
    }
  }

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
              hint: '${shown.length} khách',
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        SectionCard(
          child: SearchBox(
            hint: 'Tìm theo tên hoặc số điện thoại',
            onChanged: search,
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
              rows = [];
              hasMore = false;
              load();
            },
          ),
        ),
        if (hasMore)
          const InlineMessage(
            'Đang hiện 200 khách có dư nợ cao nhất trong kết quả. Nhập thêm tên hoặc số điện thoại để tìm chính xác.',
          ),
        BusyBar(busy),
        if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
        if (shown.isEmpty && !busy && error.isEmpty)
          EmptyState(
            icon: Icons.check_circle_outline,
            title: filter.isEmpty && !lateOnly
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
  List<Map<String, Object?>> docs = [];
  String? selected;
  String method = 'cash', error = '';
  bool busy = true;
  final amount = TextEditingController();
  Map<String, Object?>? pending;
  bool conflict = false;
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
      if (!mounted) return;
      docs = [
        for (final d in rowsOf(data))
          if (widget.onlyDocument == null || d['id'] == widget.onlyDocument) d,
      ];
      selected = docs.firstOrNull?['id'] as String?;
      amount.text = docs.isEmpty
          ? ''
          : groupedVnd(intOf(docs.first['outstanding']));
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> collect() async {
    if (busy || done.isNotEmpty || conflict) return;
    final current = docs.where((d) => d['id'] == selected).firstOrNull;
    final value = parseVnd(amount.text);
    if (current == null ||
        value <= 0 ||
        value > intOf(current['outstanding'])) {
      setState(() => error = 'Nhập số tiền lớn hơn 0 và không vượt số còn nợ.');
      return;
    }
    final body =
        pending ??
        Map<String, Object?>.unmodifiable({
          'id': const Uuid().v7(),
          'document_id': selected,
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
          body.keys.any((key) => result[key] != body[key])) {
        throw const FormatException();
      }
      done =
          'Đã thu ${vnd(value)} qua ${method == 'cash' ? 'tiền mặt' : 'chuyển khoản'}. Còn nợ ${vnd(remaining)}.';
      pending = null;
    } catch (e) {
      if (!mounted) return;
      if (e is CloudError && e.code == 'COLLECTION_CONFLICT') {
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

  @override
  Widget build(BuildContext context) {
    final current = docs.where((d) => d['id'] == selected).firstOrNull;
    final locked = busy || pending != null || done.isNotEmpty;
    final balance = intOf(current?['outstanding']);
    final value = parseVnd(amount.text);
    final over = value > balance;
    return OpsDialog(
      title: 'Thu nợ · ${widget.name}',
      busy: busy,
      error: error,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        if (done.isEmpty && !conflict && current != null)
          FilledButton(
            onPressed: busy || value <= 0 || over ? null : collect,
            child: Text(
              busy
                  ? 'Đang xác nhận…'
                  : pending != null
                  ? 'Thử lại cùng khoản thu'
                  : 'Thu tiền',
            ),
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
          if (docs.isEmpty && !busy && error.isEmpty)
            EmptyState(
              icon: Icons.check_circle_outline,
              title: widget.onlyDocument == null
                  ? 'Khách không còn nợ'
                  : 'Chứng từ này không còn nợ',
            ),
          if (done.isEmpty)
            for (final d in docs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  selected == d['id']
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: AppColors.primary,
                ),
                onTap: locked
                    ? null
                    : () => setState(() {
                        selected = '${d['id']}';
                        amount.text = groupedVnd(intOf(d['outstanding']));
                      }),
                title: Text(
                  '${DocumentRef(d['code']).title} · còn nợ ${vnd(intOf(d['outstanding']))}',
                ),
                subtitle: Text(
                  'Tổng ${vnd(intOf(d['total']))} · ${dayText(d['issued_at'])}'
                  '${DocumentRef(d['code']).recognized ? ' · ${DocumentRef(d['code']).location}' : ''}'
                  '${'${d['due_date'] ?? ''}'.isEmpty ? '' : ' · hạn ${formatDate(d['due_date'])}'}',
                ),
              ),
          if (current != null && done.isEmpty) ...[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, box) {
                final input = MoneyField(
                  groupDigits: true,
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
            else if (pending == null)
              KeyValue('Còn nợ sau thu', vnd(balance - value), bold: true),
          ],
        ],
      ),
    );
  }
}
