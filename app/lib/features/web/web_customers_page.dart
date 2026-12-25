import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_debts_page.dart';
import 'web_invoices_page.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';

/// Danh sách khách hàng: tìm, thêm, sửa, xem đã mua gì và thu nợ nhanh.
class WebCustomersPage extends StatefulWidget {
  const WebCustomersPage({
    super.key,
    required this.api,
    required this.canCollect,
    this.canReturn = false,
    this.canVoid = false,
    this.canSetDealer = false,
  });
  final CloudApi api;
  final bool canCollect, canReturn, canVoid;

  /// Loại khách quyết định bảng giá được dùng, nên chỉ người quản lý danh mục đổi.
  final bool canSetDealer;
  @override
  State<WebCustomersPage> createState() => _WebCustomersPageState();
}

class _WebCustomersPageState extends State<WebCustomersPage>
    with WebResultList<WebCustomersPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/customers';
  bool dealersOnly = false;
  @override
  Map<String, String> get filters => {if (dealersOnly) 'dealers': '1'};

  Future<void> history(Map<String, Object?> row) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CustomerHistory(page: widget, row: row),
    );
    if (mounted) await refreshPage();
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CustomerEditor(
        client: client,
        row: row,
        canSetDealer: widget.canSetDealer,
      ),
    );
    if (saved == false || !mounted) return;
    if (saved == true) toast(context, 'Đã lưu khách hàng.');
    if (row == null) {
      await load();
    } else {
      await refreshPage();
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Khách hàng',
        subtitle: 'Bấm vào khách để xem các lần mua và số tiền còn nợ.',
        actions: [
          FilledButton.icon(
            onPressed: busy ? null : () => edit(),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Thêm khách'),
          ),
        ],
      ),
      SectionCard(
        child: Row(
          children: [
            Expanded(
              child: SearchBox(
                controller: search,
                hint: 'Tìm theo tên hoặc số điện thoại',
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
      Align(
        alignment: Alignment.centerLeft,
        child: FilterChip(
          label: const Text('Khách đại lý'),
          selected: dealersOnly,
          onSelected: (v) {
            dealersOnly = v;
            load();
          },
        ),
      ),
      pager,
      BusyBar(busy),
      if (error.isNotEmpty) listError,
      if (rows.isEmpty && !busy && error.isEmpty)
        EmptyState(
          icon: Icons.people_outline,
          title: dealersOnly && search.text.trim().isEmpty
              ? 'Chưa có khách đại lý'
              : search.text.trim().isEmpty && page == 1
              ? 'Chưa có khách hàng'
              : 'Không có khách phù hợp',
          message: 'Khách được thêm tự động khi bán hàng hoặc thêm tại đây.',
          action: FilledButton(
            onPressed: () => edit(),
            child: const Text('Thêm khách'),
          ),
        )
      else
        SectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                OperationRow(
                  title: Text('${rows[i]['name']}'),
                  subtitle: Text('${rows[i]['phone']}'),
                  onTap: () => history(rows[i]),
                  trailing: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (kindLabel(rows[i]['kind']) case final String kind)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: StatusPill(kind, tone: Tone.info),
                        ),
                      if (intOf(rows[i]['debt']) > 0) ...[
                        StatusPill(
                          'Nợ ${vnd(intOf(rows[i]['debt']))}',
                          tone: Tone.warning,
                        ),
                        if (widget.canCollect)
                          TextButton(
                            onPressed: () async {
                              await showCollectDialog(
                                context,
                                client,
                                '${rows[i]['id']}',
                                '${rows[i]['name']}',
                              );
                              if (mounted) await refreshPage();
                            },
                            child: const Text('Thu nợ'),
                          ),
                      ],
                      IconButton(
                        tooltip: 'Sửa',
                        onPressed: () => edit(rows[i]),
                        icon: const Icon(Icons.edit_outlined),
                      ),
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

/// Chỉ nêu loại khách khác phụ huynh thông thường.
String? kindLabel(Object? kind) => switch (kind) {
  'dealer' => 'Đại lý',
  'school' => 'Trường học',
  _ => null,
};

/// Các hóa đơn, phiếu đổi trả và đơn may của một khách.
class _CustomerHistory extends StatefulWidget {
  const _CustomerHistory({required this.page, required this.row});
  final WebCustomersPage page;
  final Map<String, Object?> row;
  @override
  State<_CustomerHistory> createState() => _CustomerHistoryState();
}

class _CustomerHistoryState extends State<_CustomerHistory>
    with WebResultList<_CustomerHistory> {
  @override
  late final client = OpsClient(widget.page.api);
  @override
  String get endpoint => '/web/invoices';
  @override
  Map<String, String> get filters => {
    'customer_id': '${widget.row['id']}',
    'all': '1',
  };

  Future<void> open(String id) async {
    await showInvoiceDialog(
      context,
      client,
      id,
      canCollect: widget.page.canCollect,
      canReturn: widget.page.canReturn,
      canVoid: widget.page.canVoid,
    );
    if (mounted) await refreshPage();
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: '${widget.row['name']}',
    width: 640,
    busy: busy,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Đóng'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ('${widget.row['phone'] ?? ''}'.isNotEmpty)
          KeyValue('Điện thoại', '${widget.row['phone']}'),
        if (kindLabel(widget.row['kind']) case final String kind)
          KeyValue('Loại khách', kind),
        if (error.isNotEmpty) listError,
        if (rows.isEmpty && !busy && error.isEmpty)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Khách chưa mua hàng',
          ),
        for (final row in rows) ...[
          const Divider(height: 1),
          InvoiceRow(row, onTap: () => open('${row['id']}')),
        ],
        pager,
      ],
    ),
  );
}

class _CustomerEditor extends StatefulWidget {
  const _CustomerEditor({
    required this.client,
    required this.canSetDealer,
    this.row,
  });
  final OpsClient client;
  final bool canSetDealer;
  final Map<String, Object?>? row;
  @override
  State<_CustomerEditor> createState() => _CustomerEditorState();
}

class _CustomerEditorState extends State<_CustomerEditor> {
  late final name = TextEditingController(text: widget.row?['name'] as String?);
  late final phone = TextEditingController(
    text: widget.row?['phone'] as String?,
  );
  final pending = PendingSubmission(WebOperation.customer);
  final requestId = const Uuid().v7();
  late bool dealer = widget.row?['kind'] == 'dealer';
  bool saving = false;
  String error = '';

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || pending.conflict) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Nhập tên khách hàng.');
      return;
    }
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await pending.post(widget.client, {
        'request_id': requestId,
        if (widget.row != null) 'id': widget.row!['id'],
        'base_lww': widget.row?['lww_key'],
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        // Không đổi thì không gửi, để người không có quyền vẫn sửa được tên.
        if (dealer != (widget.row?['kind'] == 'dealer'))
          'kind': dealer ? 'dealer' : 'parent',
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = pending.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm khách hàng' : 'Sửa khách hàng',
    width: 420,
    busy: saving,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : save,
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context, pending.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: const Text('Lưu khách hàng'),
      ),
    ],
    child: Column(
      children: [
        TextField(
          controller: name,
          enabled: !saving,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Tên khách hàng'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: phone,
          enabled: !saving,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Số điện thoại'),
        ),
        if (widget.canSetDealer && widget.row?['kind'] != 'school')
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Khách đại lý'),
            subtitle: const Text('Được dùng bảng giá đại lý khi bán hàng.'),
            value: dealer,
            onChanged: saving ? null : (v) => setState(() => dealer = v),
          ),
      ],
    ),
  );
}
