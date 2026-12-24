import 'package:material_ui/material_ui.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_debts_page.dart';
import 'web_ops_widgets.dart';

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

class _WebCustomersPageState extends State<WebCustomersPage> {
  late final client = OpsClient(widget.api);
  final search = TextEditingController();
  List<Map<String, Object?>> rows = [];
  bool busy = false;
  String error = '';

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
      final data = await client.get('/web/customers', {
        'search': search.text.trim(),
      });
      if (mounted) setState(() => rows = rowsOf(data));
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    final name = TextEditingController(
          text: row == null ? '' : '${row['name']}',
        ),
        phone = TextEditingController(
          text: row == null ? '' : '${row['phone']}',
        );
    var saving = false;
    var problem = '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => OpsDialog(
          title: row == null ? 'Thêm khách hàng' : 'Sửa khách hàng',
          width: 420,
          busy: saving,
          error: problem,
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        setLocal(() => problem = 'Nhập tên khách hàng.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        problem = '';
                      });
                      try {
                        await client.post('/web/customers', {
                          if (row != null) 'id': row['id'],
                          'name': name.text.trim(),
                          'phone': phone.text.trim(),
                        });
                        if (context.mounted) Navigator.pop(context, true);
                      } catch (e) {
                        setLocal(() {
                          saving = false;
                          problem = friendlyError(e);
                        });
                      }
                    },
              child: const Text('Lưu khách hàng'),
            ),
          ],
          child: Column(
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Tên khách hàng'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Số điện thoại'),
              ),
            ],
          ),
        ),
      ),
    );
    name.dispose();
    phone.dispose();
    if (saved == true && mounted) {
      toast(context, 'Đã lưu khách hàng.');
      load();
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
                onChanged: (_) {},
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
      BusyBar(busy),
      if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
      if (rows.isEmpty && !busy && error.isEmpty)
        EmptyState(
          icon: Icons.people_outline,
          title: 'Chưa có khách hàng',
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
                ListTile(
                  title: Text('${rows[i]['name']}'),
                  subtitle: Text('${rows[i]['phone']}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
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
                              if (mounted) load();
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
