import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_data.dart';
import 'web_ops_widgets.dart' show foldVi;

String _cell(Object? value, bool money) => value is BigInt
    ? (money ? formatWholeVnd(value) : value.toString())
    : '${value ?? ''}';

BigInt _big(Object? v) => v is BigInt ? v : BigInt.zero;

/// Hàng chọn khoảng ngày và cửa hàng dùng chung cho các trang số liệu.
class HubControls extends StatelessWidget {
  const HubControls({super.key, required this.hub, this.showRange = true});
  final WebDataHub hub;
  final bool showRange;
  @override
  Widget build(BuildContext context) {
    final multi = hub.stores.length > 1 || hub.canAll;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (multi)
          SizedBox(
            width: 260,
            child: DropdownButtonFormField<String>(
              key: ValueKey(hub.store),
              initialValue: hub.store,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Cửa hàng',
                isDense: true,
              ),
              items: [
                if (hub.canAll)
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('Tất cả cửa hàng'),
                  ),
                for (final s in hub.stores)
                  DropdownMenuItem(
                    value: s['id'] as String,
                    child: Text(
                      '${s['name']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: hub.loading ? null : (v) => hub.load(useStore: v),
            ),
          ),
        if (showRange)
          for (final p in RangePreset.values)
            ChoiceChip(
              label: Text(p.label),
              selected: hub.preset == p,
              onSelected: hub.loading ? null : (_) => hub.load(usePreset: p),
            ),
        IconButton(
          tooltip: 'Tải lại số liệu',
          onPressed: hub.loading ? null : () => hub.load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }
}

/// Khung chung: tải lần đầu, lỗi có nút thử lại, rồi mới đến nội dung.
class HubGate extends StatelessWidget {
  const HubGate({super.key, required this.hub, required this.builder});
  final WebDataHub hub;
  final List<Widget> Function(BuildContext) builder;
  @override
  Widget build(BuildContext context) {
    if (hub.data == null && hub.error == null && !hub.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!hub.loading && hub.data == null && hub.error == null) hub.load();
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BusyBar(hub.loading),
        if (hub.error != null)
          InlineMessage(
            hub.error!,
            tone: Tone.danger,
            action: TextButton(
              onPressed: () => hub.load(),
              child: const Text('Thử lại'),
            ),
          ),
        if (hub.data == null && hub.error == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: Text('Đang tải số liệu…')),
          )
        else if (hub.data != null && !hub.loading)
          ...builder(context),
      ],
    );
  }
}

typedef Shortcut = ({
  IconData icon,
  String title,
  String hint,
  VoidCallback open,
});

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.hub,
    required this.userName,
    required this.hasReports,
    required this.shortcuts,
  });
  final WebDataHub hub;
  final String userName;
  final bool hasReports;
  final List<Shortcut> shortcuts;

  String get dateText {
    final now = hub.clock().toUtc().add(const Duration(hours: 7));
    const days = [
      'Thứ hai',
      'Thứ ba',
      'Thứ tư',
      'Thứ năm',
      'Thứ sáu',
      'Thứ bảy',
      'Chủ nhật',
    ];
    return '${days[now.weekday - 1]}, ${formatDate(now.toIso8601String().substring(0, 10))}';
  }

  List<Widget> attention(BuildContext context) {
    final d = hub.data!;
    final items = <({IconData icon, Tone tone, String text, Widget page})>[];
    final debts = d.tables['Công nợ hiện tại']!.rows;
    final late = debts.where((r) => r[5] == 'Quá hạn').length;
    if (late > 0) {
      items.add((
        icon: Icons.schedule,
        tone: Tone.danger,
        text:
            '$late khoản nợ quá hạn, tổng ${formatWholeVnd(d.totals['overdue']!)}',
        page: debtPage(hub, alert: true),
      ));
    }
    final out = d.tables['Tồn kho hiện tại']!.rows
        .where((r) => _big(r[6]) <= BigInt.zero)
        .length;
    if (out > 0) {
      items.add((
        icon: Icons.inventory_2_outlined,
        tone: Tone.warning,
        text: '$out mặt hàng đã hết hoặc đã được giữ hết',
        page: stockPage(hub, alert: true),
      ));
    }
    final today = hub.today;
    final overdueTailoring = d.tables['Đơn may riêng']!.rows
        .where(
          (r) =>
              '${r[3]}'.isNotEmpty &&
              '${r[3]}'.compareTo(today) < 0 &&
              !_closedTailoring.contains(r[4]),
        )
        .length;
    if (overdueTailoring > 0) {
      items.add((
        icon: Icons.content_cut,
        tone: Tone.warning,
        text: '$overdueTailoring đơn may riêng quá hẹn trả',
        page: tailoringPage(hub, alert: true),
      ));
    }
    if (items.isEmpty) {
      return [
        const InlineMessage(
          'Mọi thứ ổn: không có nợ quá hạn, hết hàng hay đơn may trễ hẹn.',
          tone: Tone.success,
        ),
      ];
    }
    return [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              leading: Icon(item.icon, color: toneColors(item.tone).fg),
              title: Text(item.text),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Chi tiết cảnh báo')),
                    body: item.page,
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hub,
    builder: (context, _) => PageBody(
      children: [
        PageHeader(title: 'Xin chào, $userName', subtitle: dateText),
        if (hasReports) ...[
          HubControls(hub: hub),
          const SizedBox(height: 12),
          HubGate(
            hub: hub,
            builder: (context) {
              final d = hub.data!;
              final t = d.totals;
              final rows = d.tables['Doanh thu theo ngày']!.rows;
              final top = d.tables['Sản phẩm · lãi gộp']!.rows.take(5).toList();
              return [
                Text(
                  '${d.storeLabel} · Cập nhật ${formatDateTime(hub.loadedAt?.toIso8601String())}',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                const SizedBox(height: 6),
                Text(
                  'Việc cần xử lý',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...attention(context),
                const SizedBox(height: 12),
                KpiGrid(
                  children: [
                    KpiCard(
                      label: 'Doanh thu',
                      value: formatWholeVnd(t['revenue']!),
                      icon: Icons.payments_outlined,
                      hint: '${t['invoices']} phiếu bán/may',
                    ),
                    KpiCard(
                      label: 'Lãi gộp',
                      value: formatWholeVnd(t['gross_profit']!),
                      icon: Icons.trending_up,
                      tone: Tone.success,
                    ),
                    KpiCard(
                      label: 'Khách còn nợ',
                      value: formatWholeVnd(t['debt']!),
                      icon: Icons.receipt_long_outlined,
                      tone: Tone.warning,
                      hint: 'Số hiện tại',
                    ),
                    KpiCard(
                      label: 'Nợ quá hạn',
                      value: formatWholeVnd(t['overdue']!),
                      icon: Icons.schedule,
                      tone: t['overdue']! > BigInt.zero
                          ? Tone.danger
                          : Tone.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, box) {
                    final chart = SectionCard(
                      title: 'Doanh thu theo ngày',
                      child: rows.isEmpty
                          ? const EmptyState(
                              icon: Icons.bar_chart,
                              title: 'Chưa có doanh thu trong khoảng này',
                            )
                          : RevenueChart(rows: rows),
                    );
                    final best = SectionCard(
                      title: 'Bán chạy nhất',
                      child: top.isEmpty
                          ? const Text('Chưa có sản phẩm nào được bán.')
                          : Column(
                              children: [
                                for (var i = 0; i < top.length; i++)
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      radius: 14,
                                      backgroundColor: AppColors.primarySoft,
                                      child: Text(
                                        '${i + 1}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: AppColors.primaryDark,
                                        ),
                                      ),
                                    ),
                                    title: Text('${top[i][0]}'),
                                    subtitle: Text('Đã bán ${top[i][1]}'),
                                    trailing: Text(
                                      formatWholeVnd(_big(top[i][2])),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    );
                    if (box.maxWidth < 900) {
                      return Column(
                        children: [chart, const SizedBox(height: 12), best],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: chart),
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: best),
                      ],
                    );
                  },
                ),
              ];
            },
          ),
        ] else
          const InlineMessage(
            'Tài khoản này không xem số liệu kinh doanh. Chọn chức năng bên dưới hoặc trong menu.',
          ),
        const SizedBox(height: 20),
        Text('Làm nhanh', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 900
                ? 3
                : box.maxWidth >= 560
                ? 2
                : 1;
            final width = (box.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final s in shortcuts)
                  SizedBox(
                    width: width,
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Icon(s.icon, color: AppColors.primary),
                        title: Text(s.title),
                        subtitle: Text(s.hint),
                        onTap: s.open,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

/// Biểu đồ cột doanh thu theo ngày, vẽ bằng thành phần có sẵn.
class RevenueChart extends StatelessWidget {
  const RevenueChart({super.key, required this.rows});
  final List<List<Object?>> rows;
  @override
  Widget build(BuildContext context) {
    final data = rows.length > 31 ? rows.sublist(rows.length - 31) : rows;
    var maxValue = BigInt.one;
    for (final r in data) {
      if (_big(r[1]) > maxValue) maxValue = _big(r[1]);
    }
    String short(Object? day) => '$day'.length >= 10
        ? '${'$day'.substring(8, 10)}/${'$day'.substring(5, 7)}'
        : '$day';
    return Column(
      children: [
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final r in data)
                Expanded(
                  child: Tooltip(
                    message: '${short(r[0])}: ${formatWholeVnd(_big(r[1]))}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      // Giới hạn bề ngang để kỳ chỉ có một, hai ngày không
                      // thành một mảng màu phủ kín khung.
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: (_big(r[1]) <= BigInt.zero
                              ? 0.02
                              : (_big(r[1]).toDouble() / maxValue.toDouble())
                                    .clamp(0.02, 1.0)),
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 48),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(short(data.first[0]), style: const TextStyle(fontSize: 12)),
            Text(
              'Cao nhất ${formatWholeVnd(maxValue)}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            Text(short(data.last[0]), style: const TextStyle(fontSize: 12)),
          ],
        ),
      ],
    );
  }
}

typedef ListFilter = ({String label, bool Function(List<Object?> row) test});

/// Trang danh sách có tìm kiếm và bộ lọc, đọc từ bảng của báo cáo chung.
class ReportListPage extends StatefulWidget {
  const ReportListPage({
    super.key,
    required this.hub,
    required this.title,
    required this.subtitle,
    required this.table,
    required this.columns,
    required this.searchColumns,
    required this.emptyText,
    this.money = const {},
    this.rightAligned = const {},
    this.filters = const [],
    this.initialFilter = 0,
    this.summary,
    this.badge,
  });
  final WebDataHub hub;
  final String title, subtitle, table, emptyText;
  final List<int> columns;
  final Set<int> searchColumns, money, rightAligned;
  final List<ListFilter> filters;
  final int initialFilter;
  final List<Widget> Function(List<List<Object?>> rows)? summary;
  final Widget? Function(String header, String value)? badge;
  @override
  State<ReportListPage> createState() => _ReportListPageState();
}

class _ReportListPageState extends State<ReportListPage> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  late int filter = widget.initialFilter;
  int visible = 100;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.hub,
    builder: (context, _) => PageBody(
      children: [
        PageHeader(title: widget.title, subtitle: widget.subtitle),
        HubControls(hub: widget.hub, showRange: false),
        if (widget.hub.data != null && !widget.hub.loading)
          Text(
            '${widget.hub.data!.storeLabel} · Chỉ xem',
            style: const TextStyle(color: AppColors.muted),
          ),
        const SizedBox(height: 8),
        HubGate(
          hub: widget.hub,
          builder: (context) {
            final source = widget.hub.data!.tables[widget.table]!;
            final all = source.rows;
            final needle = foldVi(search.text.trim());
            var shown = all.where((r) {
              if (widget.filters.isNotEmpty &&
                  !widget.filters[filter].test(r)) {
                return false;
              }
              if (needle.isEmpty) return true;
              return widget.searchColumns.any(
                (c) => foldVi('${r[c] ?? ''}').contains(needle),
              );
            }).toList();
            final total = shown.length;
            shown = shown.take(visible).toList();
            final columns = [
              ...widget.columns,
              if (widget.hub.store == 'all') 0,
            ];
            final headers = [for (final c in columns) source.headers[c]];
            return [
              if (widget.summary != null && filter == 0 && needle.isEmpty) ...[
                KpiGrid(children: widget.summary!(all)),
                const SizedBox(height: 16),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 320,
                    child: SearchBox(
                      hint: 'Tìm trong danh sách',
                      controller: search,
                      onChanged: (_) => setState(() => visible = 100),
                    ),
                  ),
                  for (var i = 0; i < widget.filters.length; i++)
                    ChoiceChip(
                      label: Text(widget.filters[i].label),
                      selected: filter == i,
                      onSelected: (_) => setState(() {
                        filter = i;
                        visible = 100;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                SectionCard(
                  child: EmptyState(
                    icon: Icons.inbox_outlined,
                    title: all.isEmpty
                        ? widget.emptyText
                        : 'Không có kết quả phù hợp',
                    message: all.isEmpty
                        ? null
                        : 'Thử bỏ bộ lọc hoặc đổi từ khóa.',
                  ),
                )
              else
                AppTable(
                  columns: headers,
                  rightAligned: {
                    for (var i = 0; i < columns.length; i++)
                      if (widget.rightAligned.contains(columns[i])) i,
                  },
                  badge: widget.badge == null
                      ? null
                      : (c, v) => widget.badge!(headers[c], v) ?? Text(v),
                  rows: [
                    for (final r in shown)
                      [
                        for (final c in columns)
                          _cell(r[c], widget.money.contains(c)),
                      ],
                  ],
                ),
              if (total > shown.length)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(
                    child: TextButton(
                      onPressed: () => setState(() => visible += 100),
                      child: Text('Xem thêm (${shown.length}/$total)'),
                    ),
                  ),
                ),
            ];
          },
        ),
      ],
    ),
  );
}

/// Ba trang tra cứu hiện trạng, cấu hình theo bảng báo cáo tương ứng.
Widget stockPage(WebDataHub hub, {bool alert = false}) => ReportListPage(
  initialFilter: alert ? 2 : 0,
  hub: hub,
  title: 'Kho hàng',
  subtitle: 'Số lượng tồn hiện tại của từng mặt hàng.',
  table: 'Tồn kho hiện tại',
  columns: const [1, 2, 3, 4, 5, 6],
  searchColumns: const {1, 2, 3},
  rightAligned: const {4, 5, 6},
  emptyText: 'Chưa có hàng trong kho',
  filters: [
    (label: 'Tất cả', test: (r) => true),
    (
      label: 'Sắp hết (còn 5 trở xuống)',
      test: (r) => _big(r[6]) > BigInt.zero && _big(r[6]) <= BigInt.from(5),
    ),
    (label: 'Hết hàng', test: (r) => _big(r[6]) <= BigInt.zero),
  ],
  summary: (rows) {
    var units = BigInt.zero, value = BigInt.zero;
    var out = 0;
    for (final r in rows) {
      units += _big(r[4]);
      value += _big(r[7]);
      if (_big(r[6]) <= BigInt.zero) out++;
    }
    return [
      KpiCard(
        label: 'Số mặt hàng',
        value: '${rows.length}',
        icon: Icons.checkroom,
      ),
      KpiCard(
        label: 'Tổng số lượng',
        value: '$units',
        icon: Icons.inventory_2_outlined,
      ),
      KpiCard(
        label: 'Giá trị tồn (theo giá vốn)',
        value: formatWholeVnd(value),
        icon: Icons.account_balance_wallet_outlined,
        tone: Tone.success,
      ),
      KpiCard(
        label: 'Hết hàng',
        value: '$out',
        icon: Icons.production_quantity_limits,
        tone: out > 0 ? Tone.warning : Tone.neutral,
      ),
    ];
  },
  badge: (header, value) => header == 'Khả dụng'
      ? StatusPill(
          value,
          tone: (int.tryParse(value) ?? 0) <= 0
              ? Tone.danger
              : (int.tryParse(value) ?? 0) <= 5
              ? Tone.warning
              : Tone.success,
        )
      : null,
);

Widget debtPage(WebDataHub hub, {bool alert = false}) => ReportListPage(
  initialFilter: alert ? 1 : 0,
  hub: hub,
  title: 'Công nợ',
  subtitle: 'Khách còn nợ tiền. Nợ quá hạn được tô màu đỏ.',
  table: 'Công nợ hiện tại',
  columns: const [1, 2, 3, 4, 5],
  searchColumns: const {1, 2},
  money: const {3},
  rightAligned: const {3},
  emptyText: 'Không có khoản nợ nào',
  filters: [
    (label: 'Tất cả', test: (r) => true),
    (label: 'Quá hạn', test: (r) => r[5] == 'Quá hạn'),
  ],
  summary: (rows) {
    var total = BigInt.zero, late = BigInt.zero;
    for (final r in rows) {
      total += _big(r[3]);
      if (r[5] == 'Quá hạn') late += _big(r[3]);
    }
    return [
      KpiCard(
        label: 'Số khoản nợ',
        value: '${rows.length}',
        icon: Icons.receipt_long_outlined,
      ),
      KpiCard(
        label: 'Tổng còn nợ',
        value: formatWholeVnd(total),
        icon: Icons.payments_outlined,
        tone: Tone.warning,
      ),
      KpiCard(
        label: 'Quá hạn',
        value: formatWholeVnd(late),
        icon: Icons.schedule,
        tone: late > BigInt.zero ? Tone.danger : Tone.neutral,
      ),
    ];
  },
  badge: (header, value) => header == 'Trạng thái'
      ? StatusPill(value, tone: value == 'Quá hạn' ? Tone.danger : Tone.neutral)
      : header == 'Hạn trả'
      ? Text(value.isEmpty ? 'Không hẹn' : formatDate(value))
      : null,
);

/// Đơn may không còn phải làm: đã giao khách hoặc đã hủy.
const _closedTailoring = {'Đã giao', 'Đã hủy'};

Widget tailoringPage(WebDataHub hub, {bool alert = false}) => ReportListPage(
  initialFilter: alert ? 2 : 0,
  hub: hub,
  title: 'May riêng',
  subtitle: 'Các đơn may theo số đo và tiến độ.',
  table: 'Đơn may riêng',
  columns: const [1, 2, 3, 4, 5],
  searchColumns: const {1, 2},
  money: const {5},
  rightAligned: const {5},
  emptyText: 'Chưa có đơn may riêng',
  filters: [
    (label: 'Tất cả', test: (r) => true),
    (label: 'Chưa giao', test: (r) => !_closedTailoring.contains(r[4])),
    (
      label: 'Quá hẹn',
      test: (r) =>
          '${r[3]}'.isNotEmpty &&
          '${r[3]}'.compareTo(hub.today) < 0 &&
          !_closedTailoring.contains(r[4]),
    ),
    for (final s in const ['Mới nhận', 'Đang may', 'Xong', 'Đã giao', 'Đã hủy'])
      (label: s, test: (r) => r[4] == s),
  ],
  summary: (rows) => [
    KpiCard(
      label: 'Tổng số đơn',
      value: '${rows.length}',
      icon: Icons.content_cut,
    ),
    KpiCard(
      label: 'Đang làm',
      value:
          '${rows.where((r) => r[4] == 'Mới nhận' || r[4] == 'Đang may').length}',
      icon: Icons.pending_actions,
      tone: Tone.warning,
    ),
    KpiCard(
      label: 'Đã xong, chờ giao',
      value: '${rows.where((r) => r[4] == 'Xong').length}',
      icon: Icons.check_circle_outline,
      tone: Tone.success,
    ),
  ],
  badge: (header, value) => header == 'Trạng thái cuối kỳ'
      ? StatusPill(
          value,
          tone: switch (value) {
            'Đã giao' => Tone.success,
            'Xong' => Tone.info,
            'Đang may' => Tone.warning,
            _ => Tone.neutral,
          },
        )
      : header == 'Hẹn trả'
      ? Text(value.isEmpty ? '—' : formatDate(value))
      : null,
);
