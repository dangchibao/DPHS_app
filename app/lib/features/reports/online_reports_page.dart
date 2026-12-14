import 'package:material_ui/material_ui.dart';

import '../../core/date_field.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'cloud_reports.dart';
import 'report_service.dart';
import '../../core/friendly_error.dart';

class OnlineReportsPage extends StatefulWidget {
  const OnlineReportsPage({
    super.key,
    required this.api,
    required this.exportAction,
    this.storeId,
    this.clock,
  });
  final CloudApi api;
  final String? storeId;
  final DateTime Function()? clock;
  final Future<void> Function(String, ReportTable, bool) exportAction;
  @override
  State<OnlineReportsPage> createState() => _OnlineReportsPageState();
}

class _OnlineReportsPageState extends State<OnlineReportsPage> {
  late final client = CloudReports(widget.api),
      today = (widget.clock ?? DateTime.now)()
          .toUtc()
          .add(const Duration(hours: 7))
          .toIso8601String()
          .substring(0, 10);
  late final from = TextEditingController(text: '${today.substring(0, 7)}-01'),
      to = TextEditingController(text: today);
  final year = TextEditingController();
  List<Map<String, Object?>> stores = [], schools = [];
  String? store, school, error;
  String selected = 'Doanh thu theo ngày', notice = '';
  bool busy = false, canAll = false;
  int visible = 200;
  ReportData? data;
  @override
  void initState() {
    super.initState();
    initialize();
  }

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    year.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    setState(() => busy = true);
    try {
      if (widget.api.token == null) {
        throw StateError('Cần đăng nhập cloud để xem báo cáo online.');
      }
      final options = await client.options();
      if (!mounted) return;
      setState(() {
        stores = [
          for (final row in options['stores'] as List)
            Map<String, Object?>.from(row as Map),
        ];
        schools = [
          for (final row in options['schools'] as List)
            Map<String, Object?>.from(row as Map),
        ];
        canAll = options['can_all_stores'] == true;
        store = stores.any((s) => s['id'] == widget.storeId)
            ? widget.storeId
            : stores.firstOrNull?['id'] as String?;
        error = null;
      });
      if (store != null) await load();
    } catch (e) {
      if (mounted) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      data = null;
      error = null;
    });
    try {
      final value = await client.read(
        ReportRange(
          from.text.trim(),
          to.text.trim(),
          year: year.text,
          schoolId: school,
        ),
        store!,
        isCancelled: () => !mounted,
      );
      if (mounted) {
        setState(() {
          data = value;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> rebuild() async {
    setState(() {
      busy = true;
      notice = 'Đang chuẩn bị bảng tổng hợp...';
    });
    try {
      var count = 0, more = true;
      for (var request = 0; request < 25 && more && mounted; request++) {
        final result = await client.rebuild(store!);
        count += result['processed'] as int;
        more = result['has_more'] == true;
        if (mounted) {
          setState(
            () => notice = 'Đã chuẩn bị $count chứng từ trong lượt này.',
          );
        }
      }
      if (mounted) {
        setState(
          () => notice = more
              ? 'Đã chuẩn bị $count chứng từ; bấm tiếp nếu còn dữ liệu cũ.'
              : 'Bảng tổng hợp đã sẵn sàng.',
        );
      }
      if (!more && mounted) await load();
    } catch (e) {
      if (mounted) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> export(bool pdf) async {
    setState(() => busy = true);
    try {
      final filter = data!.range,
          schoolName =
              schools
                  .where((s) => s['id'] == data!.range.schoolId)
                  .firstOrNull?['name'] ??
              'Tất cả';
      await widget.exportAction(
        '${data!.storeLabel} | $selected | ${filter.fromDay} - ${filter.toDay} | Năm: ${filter.year?.isNotEmpty == true ? filter.year : 'Tất cả'} | Trường: $schoolName',
        data!.tables[selected]!,
        pdf,
      );
    } catch (e) {
      if (mounted) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  void preset(String label) {
    final end = DateTime.parse('${today}T00:00:00Z');
    DateTime a = end, b = end;
    switch (label) {
      case '7 ngày qua':
        a = end.subtract(const Duration(days: 6));
      case 'Tháng này':
        a = DateTime.utc(end.year, end.month, 1);
      case 'Tháng trước':
        a = DateTime.utc(end.year, end.month - 1, 1);
        b = DateTime.utc(end.year, end.month, 0);
    }
    from.text = DateField.iso(a);
    to.text = DateField.iso(b);
    if (store != null && !busy) load();
  }

  @override
  Widget build(BuildContext context) {
    final table = data?.tables[selected];
    return PageBody(
      children: [
        const PageHeader(
          title: 'Báo cáo',
          subtitle:
              'Chọn cửa hàng và thời gian để xem hoặc xuất báo cáo trực tuyến.',
        ),
        BusyBar(busy),
        if (error != null)
          InlineMessage(
            error!,
            tone: Tone.danger,
            action: TextButton(
              onPressed: busy ? null : (store == null ? initialize : load),
              child: const Text('Thử lại'),
            ),
          ),
        if (notice.isNotEmpty) InlineMessage(notice),
        SectionCard(
          title: 'Chọn số liệu cần xem',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final label in const [
                    'Hôm nay',
                    '7 ngày qua',
                    'Tháng này',
                    'Tháng trước',
                  ])
                    ActionChip(
                      label: Text(label),
                      onPressed: busy ? null : () => preset(label),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 190,
                    child: DateField(
                      controller: from,
                      label: 'Từ ngày',
                      enabled: !busy,
                    ),
                  ),
                  SizedBox(
                    width: 190,
                    child: DateField(
                      controller: to,
                      label: 'Đến ngày',
                      enabled: !busy,
                    ),
                  ),
                  if (stores.isNotEmpty)
                    SizedBox(
                      width: 300,
                      child: DropdownButtonFormField<String>(
                        initialValue: store,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Cửa hàng',
                        ),
                        items: [
                          if (canAll)
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('Tất cả cửa hàng'),
                            ),
                          ...stores.map(
                            (s) => DropdownMenuItem(
                              value: s['id'] as String,
                              child: Text(
                                '${s['code']} · ${s['name']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => setState(() {
                                store = value;
                                school = null;
                              }),
                      ),
                    ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : store == null
                        ? initialize
                        : load,
                    child: const Text('Xem báo cáo'),
                  ),
                ],
              ),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Lọc theo trường, năm học'),
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 190,
                          child: TextField(
                            controller: year,
                            enabled: !busy,
                            decoration: const InputDecoration(
                              labelText: 'Năm học',
                              hintText: 'Trống = tất cả',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 300,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey(store),
                            initialValue: school ?? '',
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Trường',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Tất cả trường'),
                              ),
                              for (final s in schools.where(
                                (s) => store == 'all' || s['store_id'] == store,
                              ))
                                DropdownMenuItem(
                                  value: s['id'] as String,
                                  child: Text(
                                    s['name'] as String,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (value) => school = value?.isEmpty == true
                                      ? null
                                      : value,
                          ),
                        ),
                        if (canAll)
                          OutlinedButton(
                            onPressed: busy || store == null || store == 'all'
                                ? null
                                : rebuild,
                            child: const Text('Chuẩn bị dữ liệu cũ'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (data != null) ...[
          const SizedBox(height: 20),
          Text(data!.storeLabel, style: Theme.of(context).textTheme.titleLarge),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 12),
            child: Text(
              'Từ ${formatDate(data!.range.fromDay)} đến ${formatDate(data!.range.toDay)} · Cập nhật lúc ${formatDateTime(data!.generatedAt)}',
              style: const TextStyle(color: AppColors.muted),
            ),
          ),
          KpiGrid(
            children: [
              KpiCard(
                label: 'Doanh thu thuần',
                value: formatWholeVnd(data!.totals['revenue']!),
                icon: Icons.payments_outlined,
                hint:
                    '${data!.totals['invoices']} phiếu bán/may · ${data!.totals['returns']} đổi trả',
              ),
              KpiCard(
                label: 'Lãi gộp',
                value: formatWholeVnd(data!.totals['gross_profit']!),
                icon: Icons.trending_up,
                tone: Tone.success,
              ),
              KpiCard(
                label: 'Tiền thu trừ hoàn',
                value: formatWholeVnd(data!.totals['cashflow']!),
                icon: Icons.account_balance_wallet_outlined,
              ),
              KpiCard(
                label: 'Công nợ hiện tại',
                value: formatWholeVnd(data!.totals['debt']!),
                icon: Icons.receipt_long_outlined,
                tone: Tone.warning,
                hint: 'Quá hạn ${formatWholeVnd(data!.totals['overdue']!)}',
              ),
            ],
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, box) {
              void choose(String name) => setState(() {
                selected = name;
                visible = 200;
              });
              if (box.maxWidth < 700) {
                return DropdownButtonFormField<String>(
                  key: ValueKey(selected),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Loại báo cáo'),
                  items: [
                    for (final name in data!.tables.keys)
                      DropdownMenuItem(
                        value: name,
                        child: Text(name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (name) {
                          if (name != null) choose(name);
                        },
                );
              }
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in data!.tables.keys)
                    ChoiceChip(
                      label: Text(name),
                      selected: selected == name,
                      onSelected: busy ? null : (_) => choose(name),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => export(false),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('Xuất Excel'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => export(true),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Xuất PDF'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (table != null && table.rows.isEmpty)
            const SectionCard(
              child: EmptyState(
                icon: Icons.inbox_outlined,
                title: 'Không có dữ liệu trong khoảng này',
                message: 'Thử chọn khoảng ngày rộng hơn.',
              ),
            ),
          if (table != null && table.rows.isNotEmpty)
            AppTable(
              columns: table.headers,
              rightAligned: table.moneyColumns,
              rows: [
                for (final row in table.rows.take(visible))
                  [
                    for (var c = 0; c < row.length; c++)
                      row[c] is BigInt
                          ? table.moneyColumns.contains(c)
                                ? formatWholeVnd(row[c] as BigInt)
                                : (row[c] as BigInt).toString()
                          : '${row[c] ?? ''}',
                  ],
              ],
            ),
          if (table != null && table.rows.length > visible)
            Center(
              child: TextButton(
                onPressed: () => setState(() => visible += 200),
                child: Text('Xem thêm ($visible/${table.rows.length} dòng)'),
              ),
            ),
        ],
      ],
    );
  }
}
