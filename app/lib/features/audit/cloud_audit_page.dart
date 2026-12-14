import 'audit_archives_page.dart';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/format.dart';
import 'audit_page.dart' show actionLabels;
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class CloudAuditPage extends StatefulWidget {
  const CloudAuditPage({
    super.key,
    required this.api,
    required this.storeId,
    this.canArchive = false,
  });
  final CloudApi api;
  final String storeId;
  final bool canArchive;
  @override
  State<CloudAuditPage> createState() => _CloudAuditPageState();
}

class _CloudAuditPageState extends State<CloudAuditPage> {
  final user = TextEditingController(),
      device = TextEditingController(),
      entity = TextEditingController();
  List<Map<String, dynamic>> stores = [], rows = [];
  late String store = widget.storeId;
  String action = '', severity = '', cursor = '', error = '';
  String loadedFilter = '';
  bool busy = false, more = false, owner = false;
  late DateTime to = DateTime.now().toUtc().add(const Duration(hours: 7));
  late DateTime from = to.subtract(const Duration(days: 7));
  String day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  @override
  void initState() {
    super.initState();
    initialize();
  }

  @override
  void dispose() {
    user.dispose();
    device.dispose();
    entity.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    try {
      final data = await widget.api.send('/audit/options');
      if (!mounted) return;
      setState(() {
        stores = (data['stores'] as List).cast<Map<String, dynamic>>();
        owner = data['can_all_stores'] == true;
      });
      await load();
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  Future<void> load({bool next = false}) async {
    if (busy) return;
    final filters = {
      'store': store,
      'from': day(from),
      'to': day(to),
      'user_id': user.text.trim(),
      'device_id': device.text.trim(),
      'entity_id': entity.text.trim(),
      'action': action,
      'severity': severity,
    };
    final filterKey = Uri(queryParameters: filters).query;
    setState(() {
      busy = true;
      error = '';
      if (!next) {
        rows = [];
        cursor = '';
      }
    });
    try {
      final query = Uri(
        queryParameters: {
          ...filters,
          if (next && filterKey == loadedFilter) 'cursor': cursor,
        },
      ).query;
      final data = await widget.api.send('/audit/read?$query');
      if (mounted) {
        setState(() {
          rows = (data['rows'] as List).cast<Map<String, dynamic>>();
          cursor = data['cursor'] as String;
          more = data['has_more'] == true;
          loadedFilter = filterKey;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> dates() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(start: from, end: to),
    );
    if (picked != null && mounted) {
      setState(() {
        from = picked.start;
        to = picked.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    key: ValueKey((loadedFilter, cursor)),
    children: [
      const PageHeader(
        title: 'Nhật ký hoạt động',
        subtitle: 'Giờ Việt Nam · Mỗi lần xem tối đa 31 ngày. Chọn một dòng để xem chi tiết.',
      ),
      SectionCard(
        child: Wrap(
          spacing: Gap.md,
          runSpacing: Gap.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<String>(
                initialValue: store,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Cửa hàng'),
                items: [
                  if (owner)
                    const DropdownMenuItem(
                      value: 'all',
                      child: Text('Toàn hệ thống'),
                    ),
                  for (final s in stores)
                    DropdownMenuItem(
                      value: s['id'] as String,
                      child: Text('${s['code']} · ${s['name']}'),
                    ),
                ],
                onChanged: busy ? null : (v) => setState(() => store = v!),
              ),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : dates,
              icon: const Icon(Icons.date_range_outlined),
              label: Text('${formatDate(day(from))} - ${formatDate(day(to))}'),
            ),
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<String>(
                initialValue: action,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Thao tác'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Tất cả thao tác'),
                  ),
                  for (final a in actionLabels.entries)
                    DropdownMenuItem(value: a.key, child: Text(a.value)),
                ],
                onChanged: busy ? null : (v) => setState(() => action = v!),
              ),
            ),
            SizedBox(
              width: 180,
              child: DropdownButtonFormField<String>(
                initialValue: severity,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Mức độ'),
                items: [
                  for (final x in [
                    ('', 'Tất cả'),
                    ('normal', 'Bình thường'),
                    ('sensitive', 'Nhạy cảm'),
                    ('critical', 'Nghiêm trọng'),
                  ])
                    DropdownMenuItem(value: x.$1, child: Text(x.$2)),
                ],
                onChanged: busy ? null : (v) => setState(() => severity = v!),
              ),
            ),
            for (final entry in [
              (user, 'ID nhân viên'),
              (device, 'ID thiết bị'),
              (entity, 'ID chứng từ/đối tượng'),
            ])
              SizedBox(
                width: 200,
                child: TextField(
                  controller: entry.$1,
                  decoration: InputDecoration(labelText: entry.$2),
                ),
              ),
            FilledButton(
              onPressed: busy ? null : () => load(),
              child: const Text('Xem nhật ký'),
            ),
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Kho nhật ký cũ')),
                          body: AuditArchivesPage(
                            api: widget.api,
                            storeId: store == 'all' ? widget.storeId : store,
                            canArchive: widget.canArchive,
                          ),
                        ),
                      ),
                    ),
              child: const Text('Kho nhật ký cũ'),
            ),
          ],
        ),
      ),
      const SizedBox(height: Gap.md),
      BusyBar(busy),
      if (error.isNotEmpty) ...[
        InlineMessage(error, tone: Tone.danger),
        const SizedBox(height: Gap.md),
      ],
      if (rows.isEmpty && !busy && error.isEmpty)
        const EmptyState(
          icon: Icons.history_outlined,
          title: 'Không có hoạt động trong khoảng này',
          message: 'Đổi ngày hoặc bộ lọc rồi bấm Xem nhật ký. Nếu chưa thấy, bấm Trang tiếp.',
        )
      else
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: ValueKey(r['id']),
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  '${actionLabels[r['action']] ?? r['action']} · ${r['document_code'] ?? r['entity_id']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${formatDateTime(r['client_time'])}\n${r['user_id'] ?? 'Hệ thống'} · ${r['store_id']}',
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SelectableText(
                        'Lý do: ${r['reason']}\n${const JsonEncoder.withIndent('  ').convert(jsonDecode(r['changes_json'] as String))}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      const SizedBox(height: Gap.md),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: more && !busy ? () => load(next: true) : null,
          child: const Text('Trang tiếp'),
        ),
      ),
    ],
  );
}
