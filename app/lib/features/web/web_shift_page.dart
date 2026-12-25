import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_slips.dart';

/// Ngày hôm nay theo giờ Việt Nam, dạng yyyy-MM-dd.
String vnToday() => DateTime.now()
    .toUtc()
    .add(const Duration(hours: 7))
    .toIso8601String()
    .substring(0, 10);

/// Tiền đã thu, đã hoàn trong một ngày để thu ngân đối chiếu két cuối ca.
/// Chỉ đọc sổ thanh toán. Tiền đầu ca và tiền đếm được chỉ tính tại chỗ.
class WebShiftPage extends StatefulWidget {
  const WebShiftPage({
    super.key,
    required this.api,
    required this.storeId,
    required this.canViewAll,
  });
  final CloudApi api;
  final String storeId;
  final bool canViewAll;
  @override
  State<WebShiftPage> createState() => _WebShiftPageState();
}

class _WebShiftPageState extends State<WebShiftPage> {
  static const storage = FlutterSecureStorage();
  late final client = OpsClient(widget.api);
  late final floatKey = 'web_drawer:${widget.api.baseUrl}:${widget.storeId}';
  final opening = TextEditingController(), counted = TextEditingController();
  late bool all = widget.canViewAll;
  String day = vnToday(), error = '';
  Map<String, Object?>? data;
  bool busy = false, printing = false;
  int ticket = 0, page = 1;

  @override
  void initState() {
    super.initState();
    restoreFloat();
    load();
  }

  @override
  void dispose() {
    opening.dispose();
    counted.dispose();
    super.dispose();
  }

  /// Tiền lẻ đầu ca thường giống nhau mỗi ngày nên nhớ lại trên trình duyệt.
  Future<void> restoreFloat() async {
    try {
      final saved = int.tryParse(await storage.read(key: floatKey) ?? '');
      if (mounted && saved != null && opening.text.isEmpty) {
        setState(() => opening.text = groupedVnd(saved));
      }
    } catch (_) {
      // Trình duyệt chặn bộ nhớ thì nhập lại mỗi lần.
    }
  }

  Future<void> saveFloat() async {
    try {
      await storage.write(key: floatKey, value: '${parseVnd(opening.text)}');
    } catch (_) {
      // Không nhớ được thì vẫn tính bình thường.
    }
  }

  Future<void> load({int target = 1, bool fresh = false}) async {
    final mine = ++ticket;
    setState(() {
      busy = true;
      error = '';
      // Không để số của ngày cũ đứng dưới ngày mới chọn.
      if (fresh) data = null;
    });
    try {
      final result = await client.get('/web/shift', {
        'day': day,
        if (all) 'all': '1',
        if (target > 1) 'page': '$target',
      });
      if (!mounted || mine != ticket) return;
      if (result['day'] != day || result['all'] != all) {
        throw const FormatException();
      }
      setState(() {
        data = result;
        page = target;
      });
    } catch (e) {
      if (mounted && mine == ticket) {
        setState(() {
          data = null;
          error = friendlyError(e);
        });
      }
    } finally {
      if (mounted && mine == ticket) setState(() => busy = false);
    }
  }

  void show(String next) {
    day = next;
    counted.clear();
    load(fresh: true);
  }

  void move(int days) => show(
    DateTime.parse('${day}T00:00:00Z')
        .add(Duration(days: days))
        .toIso8601String()
        .substring(0, 10),
  );

  Future<void> pickDay() async {
    final today = DateTime.parse(vnToday());
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(day),
      currentDate: today,
      firstDate: DateTime(2024),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    show(
      DateTime.utc(
        picked.year,
        picked.month,
        picked.day,
      ).toIso8601String().substring(0, 10),
    );
  }

  static String label(Object? source, Object? direction) =>
      direction == 'refund'
      ? 'Hoàn tiền khách'
      : switch (source) {
          'sale' => 'Bán hàng',
          'deposit' => 'Cọc đơn may',
          'debt' => 'Thu công nợ',
          'return' => 'Thu thêm khi đổi hàng',
          _ => 'Khoản khác',
        };
  static const kinds = [
    'Bán hàng',
    'Cọc đơn may',
    'Thu công nợ',
    'Thu thêm khi đổi hàng',
    'Khoản khác',
    'Hoàn tiền khách',
  ];
  static int signed(Map<String, Object?> row) =>
      (row['direction'] == 'refund' ? -1 : 1) * intOf(row['amount']);
  static String way(Object? method) =>
      method == 'cash' ? 'Tiền mặt' : 'Chuyển khoản';

  @override
  Widget build(BuildContext context) {
    final today = vnToday(), result = data;
    return PageBody(
      children: [
        PageHeader(
          title: 'Tiền trong ca',
          subtitle: 'Tiền đã thu và đã hoàn trong ngày, tính theo giờ Việt Nam. Dùng để đối chiếu két khi hết ca.',
          actions: [
            OutlinedButton.icon(
              onPressed: busy ? null : () => load(target: page),
              icon: const Icon(Icons.refresh),
              label: const Text('Tải lại'),
            ),
          ],
        ),
        SectionCard(
          child: Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Một khối liền để nút chuyển ngày không rớt dòng trên điện thoại.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Ngày trước',
                    onPressed: () => move(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Flexible(
                    child: OutlinedButton(
                      onPressed: pickDay,
                      child: Text(
                        day == today
                            ? 'Hôm nay, ${formatDate(day)}'
                            : formatDate(day),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ngày sau',
                    onPressed: day.compareTo(today) < 0 ? () => move(1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              if (widget.canViewAll)
                for (final (value, text) in const [
                  (true, 'Cả cửa hàng'),
                  (false, 'Tôi thu'),
                ])
                  ChoiceChip(
                    label: Text(text),
                    selected: all == value,
                    onSelected: (_) {
                      if (all == value) return;
                      all = value;
                      counted.clear();
                      load(fresh: true);
                    },
                  ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        BusyBar(busy),
        if (error.isNotEmpty)
          InlineMessage(
            error,
            tone: Tone.danger,
            action: TextButton(
              onPressed: () => load(fresh: true),
              child: const Text('Thử lại'),
            ),
          ),
        if (result != null) ...summary(result),
      ],
    );
  }

  List<Widget> summary(Map<String, Object?> result) {
    final groups = rowsOf(result, 'groups'), rows = rowsOf(result);
    int net(String method, [String? kind]) => groups
        .where(
          (g) =>
              g['method'] == method &&
              (kind == null || label(g['source'], g['direction']) == kind),
        )
        .fold(0, (n, g) => n + signed(g));
    int count([String? kind]) => groups
        .where(
          (g) => kind == null || label(g['source'], g['direction']) == kind,
        )
        .fold(0, (n, g) => n + intOf(g['count']));
    final cash = net('cash'), bank = net('bank');
    final sales = Map<String, Object?>.from(result['sales'] as Map);
    final expected = parseVnd(opening.text) + cash;
    final difference = parseVnd(counted.text) - expected;
    final staff = rowsOf(result, 'staff');
    String staffName(Map<String, Object?> s) =>
        '${s['display_name']}'.isEmpty ? 'Không rõ' : '${s['display_name']}';
    final byKind = [
      for (final kind in kinds)
        if (count(kind) > 0)
          [
            kind,
            '${count(kind)}',
            vnd(net('cash', kind)),
            vnd(net('bank', kind)),
          ],
      ['Cộng', '${count()}', vnd(cash), vnd(bank)],
    ];
    final byStaff = [
      for (final s in staff)
        [staffName(s), vnd(intOf(s['cash'])), vnd(intOf(s['bank']))],
    ];

    /// Bản giấy để hai người ký khi giao ca. Không ghi gì vào sổ.
    Future<void> printSlip() async {
      setState(() => printing = true);
      try {
        await showSlip(
          context,
          client,
          Slip(
            title: 'PHIẾU ĐỐI CHIẾU TIỀN',
            info: [
              'Ngày: ${formatDate(day)}',
              all
                  ? 'Phạm vi: cả cửa hàng'
                  : 'Người thu: ${staff.isEmpty ? '' : staffName(staff.first)}',
              'In lúc: ${dayText(DateTime.now().toUtc().toIso8601String())}',
            ],
            tables: [
              SlipTable(const [
                'Loại',
                'Số khoản',
                'Tiền mặt',
                'Chuyển khoản',
              ], byKind),
              if (all && byStaff.isNotEmpty)
                SlipTable(const [
                  'Nhân viên',
                  'Tiền mặt',
                  'Chuyển khoản',
                ], byStaff),
            ],
            totals: [
              (
                'Hàng bán trong ngày',
                '${vnd(intOf(sales['total']))} (${intOf(sales['count'])} hóa đơn)',
              ),
              ('Tiền đầu ca', vnd(parseVnd(opening.text))),
              ('Tiền mặt thu trong ngày', vnd(cash)),
              ('Phải có trong két', vnd(expected)),
              (
                'Tiền đếm được',
                counted.text.isEmpty ? '' : vnd(parseVnd(counted.text)),
              ),
            ],
            total: counted.text.isEmpty
                ? null
                : (
                    difference == 0
                        ? 'KHỚP'
                        : difference > 0
                        ? 'THỪA'
                        : 'THIẾU',
                    vnd(difference.abs()),
                  ),
            signatures: const ['Người giao', 'Người nhận'],
          ),
        );
      } catch (e) {
        if (mounted) toast(context, friendlyError(e));
      } finally {
        if (mounted) setState(() => printing = false);
      }
    }

    return [
      KpiGrid(
        children: [
          KpiCard(
            label: 'Tiền mặt',
            value: vnd(cash),
            icon: Icons.payments_outlined,
            tone: Tone.success,
            hint: 'Đã trừ tiền hoàn khách',
          ),
          KpiCard(
            label: 'Chuyển khoản',
            value: vnd(bank),
            icon: Icons.account_balance_outlined,
            hint: 'So với sao kê ngân hàng',
          ),
          KpiCard(
            label: 'Hàng bán trong ngày',
            value: vnd(intOf(sales['total'])),
            icon: Icons.receipt_long_outlined,
            hint: '${intOf(sales['count'])} hóa đơn, kể cả ghi nợ',
          ),
        ],
      ),
      const SizedBox(height: Gap.md),
      SectionCard(
        title: 'Đếm két',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 220,
                  child: MoneyField(
                    controller: opening,
                    label: 'Tiền đầu ca',
                    onChanged: (_) {
                      setState(() {});
                      saveFloat();
                    },
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: MoneyField(
                    controller: counted,
                    label: 'Tiền đếm được',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            KeyValue('Phải có trong két', vnd(expected), bold: true),
            if (counted.text.isNotEmpty)
              InlineMessage(
                difference == 0
                    ? 'Khớp với sổ.'
                    : difference > 0
                    ? 'Thừa ${vnd(difference)} so với sổ.'
                    : 'Thiếu ${vnd(-difference)} so với sổ.',
                tone: difference == 0 ? Tone.success : Tone.warning,
              ),
            Text(
              all
                  ? 'Đang tính tiền mặt của mọi nhân viên. Hai ô trên chỉ để tính, không ghi vào sổ.'
                  : 'Chỉ tính tiền mặt do bạn thu. Hai ô trên chỉ để tính, không ghi vào sổ.',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: printing ? null : printSlip,
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('In phiếu đối chiếu'),
            ),
          ],
        ),
      ),
      const SizedBox(height: Gap.md),
      if (groups.isEmpty)
        const EmptyState(
          icon: Icons.payments_outlined,
          title: 'Chưa có khoản thu hoặc hoàn tiền',
        )
      else ...[
        AppTable(
          columns: const ['Loại', 'Số khoản', 'Tiền mặt', 'Chuyển khoản'],
          rightAligned: const {1, 2, 3},
          rows: byKind,
        ),
        const SizedBox(height: Gap.md),
        if (all) ...[
          AppTable(
            columns: const ['Nhân viên', 'Tiền mặt', 'Chuyển khoản'],
            rightAligned: const {1, 2},
            rows: byStaff,
          ),
          const SizedBox(height: Gap.md),
        ],
        ResultPager(
          page: page,
          more: result['has_more'] == true,
          busy: busy,
          onPage: (p) => load(target: p),
        ),
        AppTable(
          columns: [
            'Phiếu',
            'Giờ',
            'Loại',
            'Hình thức',
            'Số tiền',
            'Khách',
            if (all) 'Người thu',
          ],
          rightAligned: const {4},
          rows: [
            for (final r in rows)
              [
                DocumentRef(r['code']).title,
                dayText(r['created_at']).split(' ').last,
                label(r['source'], r['direction']),
                way(r['method']),
                vnd(signed(r)),
                '${r['customer_name'] ?? 'Khách lẻ'}',
                if (all) '${r['user_name'] ?? 'Không rõ'}',
              ],
          ],
        ),
      ],
    ];
  }
}
