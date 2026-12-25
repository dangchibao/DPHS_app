import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_debts_page.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';

/// Danh sách khách hàng: tìm, thêm, sửa và thu nợ nhanh.
class WebCustomersPage extends StatefulWidget {
  const WebCustomersPage({
    super.key,
    required this.api,
    required this.canCollect,
  });
  final CloudApi api;
  final bool canCollect;
  @override
  State<WebCustomersPage> createState() => _WebCustomersPageState();
}

class _WebCustomersPageState extends State<WebCustomersPage>
    with WebResultList<WebCustomersPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/customers';

  Future<void> edit([Map<String, Object?>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CustomerEditor(client: client, row: row),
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
        subtitle: 'Danh sách khách mua hàng và số tiền còn nợ.',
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
      pager,
      BusyBar(busy),
      if (error.isNotEmpty) listError,
      if (rows.isEmpty && !busy && error.isEmpty)
        EmptyState(
          icon: Icons.people_outline,
          title: search.text.trim().isEmpty && page == 1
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
                  trailing: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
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

class _CustomerEditor extends StatefulWidget {
  const _CustomerEditor({required this.client, this.row});
  final OpsClient client;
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
      ],
    ),
  );
}
