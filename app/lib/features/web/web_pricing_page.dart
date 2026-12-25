import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/widgets.dart';
import '../pricing/percentage.dart';
import 'web_ops_widgets.dart';

const _customerKinds = {
  'parent': 'Phụ huynh',
  'school': 'Trường',
  'dealer': 'Đại lý',
};

DateTime? _vnDate(Object? iso) {
  final t = DateTime.tryParse('$iso')?.toUtc().add(const Duration(hours: 7));
  return t == null ? null : DateTime(t.year, t.month, t.day);
}

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Ngày (giờ Việt Nam) đổi sang mốc UTC 00:00 giờ VN của ngày đó.
String _utcStart(DateTime d) => DateTime.utc(
  d.year,
  d.month,
  d.day,
).subtract(const Duration(hours: 7)).toIso8601String();

String _percent(int bp) =>
    '${bp ~/ 100}${bp % 100 == 0 ? '' : ',${(bp % 100).toString().padLeft(2, '0').replaceFirst(RegExp(r'0$'), '')}'}%';

/// Mô tả ngắn điều kiện áp dụng của một bảng giá/khuyến mãi.
String ruleScope(Map<String, Object?> rule, Map<String, String> schools) {
  final c = Map<String, Object?>.from(rule['config'] as Map);
  final parts = <String>[];
  if (c['school_id'] != null) {
    parts.add('Trường ${schools['${c['school_id']}'] ?? 'đã xóa'}');
  }
  if (c['customer_kind'] != null) {
    parts.add(
      _customerKinds['${c['customer_kind']}'] ?? '${c['customer_kind']}',
    );
  }
  final from = _vnDate(c['starts_at']), to = _vnDate(c['ends_at']);
  if (from != null || to != null) {
    // ends_at là đầu ngày kế tiếp nên hiển thị lùi một ngày.
    parts.add(
      '${from == null ? '...' : _dmy(from)} – ${to == null ? '...' : _dmy(to.subtract(const Duration(days: 1)))}',
    );
  }
  if (intOf(c['min_quantity']) > 1) parts.add('từ ${c['min_quantity']} món');
  if (intOf(c['min_total']) > 0) parts.add('từ ${vnd(intOf(c['min_total']))}');
  final voucher = c['voucher'];
  if (voucher is String && voucher.isNotEmpty) parts.add('mã $voucher');
  return parts.isEmpty ? 'Mọi đơn hàng' : parts.join(' · ');
}

/// Bảng giá (giá riêng từng mặt hàng) và khuyến mãi (giảm tiền / giảm %).
class WebPricingPage extends StatefulWidget {
  const WebPricingPage({super.key, required this.api, required this.canEdit});
  final CloudApi api;
  final bool canEdit;
  @override
  State<WebPricingPage> createState() => _WebPricingPageState();
}

class _WebPricingPageState extends State<WebPricingPage> {
  late final client = OpsClient(widget.api);
  List<Map<String, Object?>> rows = [], schools = [];
  bool busy = false;
  String error = '';

  Map<String, String> get schoolNames => {
    for (final s in schools) '${s['id']}': '${s['name']}',
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      rows = [];
      schools = [];
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/pricing');
      if (mounted) {
        setState(() {
          rows = rowsOf(data);
          schools = rowsOf(data, 'schools');
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RuleEditor(client: client, schools: schools, row: row),
    );
    if (saved == false || !mounted) return;
    if (saved == true) {
      toast(context, 'Đã lưu. Áp dụng cho các đơn bán từ bây giờ.');
    }
    load();
  }

  String content(Map<String, Object?> r) {
    final c = Map<String, Object?>.from(r['config'] as Map);
    if (r['kind'] == 'price_list') {
      return '${(r['items'] as List).length} mặt hàng có giá riêng';
    }
    return c['discount_type'] == 'percent'
        ? 'Giảm ${_percent(intOf(c['value']))}'
        : 'Giảm ${vnd(intOf(c['value']))}';
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Bảng giá & khuyến mãi',
        subtitle: 'Bảng giá riêng cho trường, đại lý; khuyến mãi giảm tiền hoặc giảm % theo điều kiện. Quầy bán chọn ngay khi lập hóa đơn.',
        actions: [
          if (widget.canEdit)
            FilledButton.icon(
              onPressed: busy || error.isNotEmpty ? null : () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Tạo mới'),
            ),
        ],
      ),
      BusyBar(busy),
      if (error.isNotEmpty)
        InlineMessage(
          error,
          tone: Tone.danger,
          action: TextButton(onPressed: load, child: const Text('Thử lại')),
        ),
      if (rows.isEmpty && !busy && error.isEmpty)
        const EmptyState(
          icon: Icons.sell_outlined,
          title: 'Chưa có bảng giá hay khuyến mãi',
          message:
              'Tạo bảng giá riêng cho một trường hoặc khuyến mãi theo mùa.',
        )
      else if (rows.isNotEmpty)
        AppTable(
          columns: const [
            'Tên',
            'Loại',
            'Nội dung',
            'Áp dụng cho',
            'Trạng thái',
          ],
          onRowTap: widget.canEdit ? (i) => edit(rows[i]) : null,
          rows: [
            for (final r in rows)
              [
                '${r['name']}',
                r['kind'] == 'price_list' ? 'Bảng giá' : 'Khuyến mãi',
                content(r),
                ruleScope(r, schoolNames),
                r['active'] == 1 ? 'Đang áp dụng' : 'Đã ngừng',
              ],
          ],
          badge: (c, v) => c == 4
              ? StatusPill(
                  v,
                  tone: v == 'Đang áp dụng' ? Tone.success : Tone.neutral,
                )
              : Text(v),
        ),
    ],
  );
}

class _PriceLine {
  _PriceLine(this.variantId, this.label, this.listPrice, int price)
    : controller = TextEditingController(
        text: price > 0 ? groupedVnd(price) : '',
      );
  final String variantId, label;
  final int listPrice;
  final TextEditingController controller;
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({required this.client, required this.schools, this.row});
  final OpsClient client;
  final List<Map<String, Object?>> schools;
  final Map<String, Object?>? row;
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late final Map<String, Object?> cfg = Map<String, Object?>.from(
    (widget.row?['config'] as Map?) ?? const {},
  );
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late String kind = '${widget.row?['kind'] ?? 'price_list'}';
  late bool active = widget.row?['active'] != 0;
  late String? schoolId = cfg['school_id'] as String?;
  late String? customerKind = cfg['customer_kind'] as String?;
  late DateTime? from = _vnDate(cfg['starts_at']);
  late DateTime? to = _vnDate(cfg['ends_at'])
      ?.subtract(const Duration(days: 1));
  late final minQuantity = TextEditingController(
    text: '${intOf(cfg['min_quantity']) < 1 ? 1 : cfg['min_quantity']}',
  );
  late final minTotal = TextEditingController(
    text: intOf(cfg['min_total']) > 0
        ? groupedVnd(intOf(cfg['min_total']))
        : '',
  );
  late bool allowCombo = cfg['allow_combo'] == true;
  late bool allowPriceList = cfg['allow_price_list'] == true;
  late String discountType = cfg['discount_type'] == 'percent'
      ? 'percent'
      : 'fixed';
  late final value = TextEditingController(
    text: widget.row == null || intOf(cfg['value']) == 0
        ? ''
        : discountType == 'percent'
        ? _percent(intOf(cfg['value'])).replaceAll('%', '')
        : groupedVnd(intOf(cfg['value'])),
  );
  late final voucher = TextEditingController(text: '${cfg['voucher'] ?? ''}');
  late final lines = [
    for (final i in (widget.row?['items'] as List? ?? const []))
      _PriceLine(
        '${(i as Map)['variant_id']}',
        '${i['name']} · ${i['size']} · ${i['color']}',
        intOf(i['list_price']),
        intOf(i['price']),
      ),
  ];
  late final ruleId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final pending = PendingSubmission(WebOperation.pricing);
  final requestId = const Uuid().v7();
  bool busy = false, scanning = false;
  String error = '';

  @override
  void dispose() {
    for (final c in [name, minQuantity, minTotal, value, voucher]) {
      c.dispose();
    }
    for (final l in lines) {
      l.controller.dispose();
    }
    super.dispose();
  }

  Future<void> pickDate(bool start) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? from : to) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => start ? from = picked : to = picked);
  }

  Future<void> save() async {
    if (busy || scanning || pending.conflict) return;
    var discount = 0;
    String? problem;
    if (name.text.trim().isEmpty) {
      problem = 'Nhập tên.';
    } else if (kind == 'price_list' &&
        (lines.isEmpty || lines.any((l) => parseVnd(l.controller.text) <= 0))) {
      problem = 'Thêm ít nhất một mặt hàng và nhập giá lớn hơn 0 cho mỗi dòng.';
    } else if (from != null && to != null && to!.isBefore(from!)) {
      problem = 'Ngày kết thúc phải sau hoặc cùng ngày bắt đầu.';
    } else if (kind == 'promotion') {
      if (discountType == 'percent') {
        try {
          discount = percentBasisPoints(value.text);
        } on ArgumentError catch (e) {
          problem = e.message.toString();
        }
      } else {
        discount = parseVnd(value.text);
        if (discount <= 0 || discount > maxVnd) {
          problem = 'Nhập số tiền giảm hợp lệ lớn hơn 0.';
        }
      }
    }
    if (problem != null) {
      setState(() => error = problem!);
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, {
        'id': requestId,
        'rule_id': ruleId,
        'update': widget.row != null,
        'base_lww': widget.row?['lww_key'],
        'kind': kind,
        'name': name.text.trim(),
        'active': active,
        'config': {
          'school_id': schoolId,
          'customer_kind': customerKind,
          'starts_at': from == null ? null : _utcStart(from!),
          // Kết thúc hết ngày đã chọn: mốc đầu ngày kế tiếp.
          'ends_at': to == null
              ? null
              : _utcStart(to!.add(const Duration(days: 1))),
          'min_total': parseVnd(minTotal.text),
          'min_quantity': int.tryParse(minQuantity.text) ?? 1,
          'allow_combo': allowCombo,
          'allow_price_list': kind == 'promotion' && allowPriceList,
          if (kind == 'price_list')
            'prices': {
              for (final l in lines) l.variantId: parseVnd(l.controller.text),
            },
          if (kind == 'promotion') ...{
            'discount_type': discountType,
            'value': discount,
            'voucher': voucher.text.trim().toUpperCase(),
          },
        },
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pending.message(e);
        });
      }
    }
  }

  Widget dateButton(String label, DateTime? date, bool start) => Expanded(
    child: OutlinedButton.icon(
      onPressed: busy ? null : () => pickDate(start),
      icon: const Icon(Icons.event_outlined),
      label: Text(date == null ? label : '$label ${_dmy(date)}'),
    ),
  );

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Tạo bảng giá / khuyến mãi' : 'Sửa quy tắc',
    width: 680,
    busy: busy,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : save,
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, pending.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy || scanning ? null : save,
        child: Text(kind == 'price_list' ? 'Lưu bảng giá' : 'Lưu khuyến mãi'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InlineMessage(
          'Giá mới áp dụng cho đơn bán sau khi lưu. Hóa đơn cũ giữ nguyên giá.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: name,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Tên'),
        ),
        if (widget.row == null)
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'price_list', label: Text('Bảng giá riêng')),
              ButtonSegment(value: 'promotion', label: Text('Khuyến mãi')),
            ],
            selected: {kind},
            onSelectionChanged: busy || scanning
                ? null
                : (s) => setState(() => kind = s.first),
          )
        else
          Text(
            kind == 'price_list' ? 'Loại: Bảng giá riêng' : 'Loại: Khuyến mãi',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 12),
        const Text(
          'Áp dụng khi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        DropdownButtonFormField<String?>(
          key: ValueKey('school-$schoolId'),
          initialValue: schoolId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Trường'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Mọi trường')),
            for (final s in widget.schools)
              DropdownMenuItem(
                value: '${s['id']}',
                child: Text('${s['name']}'),
              ),
          ],
          onChanged: busy ? null : (v) => setState(() => schoolId = v),
        ),
        DropdownButtonFormField<String?>(
          key: ValueKey('kind-$customerKind'),
          initialValue: customerKind,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Loại khách'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Mọi khách')),
            for (final e in _customerKinds.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: busy ? null : (v) => setState(() => customerKind = v),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            dateButton('Từ ngày', from, true),
            if (from != null)
              IconButton(
                tooltip: 'Bỏ ngày bắt đầu',
                onPressed: busy ? null : () => setState(() => from = null),
                icon: const Icon(Icons.close),
              ),
            const SizedBox(width: 8),
            dateButton('Đến hết ngày', to, false),
            if (to != null)
              IconButton(
                tooltip: 'Bỏ ngày kết thúc',
                onPressed: busy ? null : () => setState(() => to = null),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MoneyField(
                controller: minQuantity,
                label: 'Số món tối thiểu',
                money: false,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: MoneyField(
                controller: minTotal,
                label: 'Tiền hàng tối thiểu',
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cho dùng cùng combo'),
          value: allowCombo,
          onChanged: busy ? null : (v) => setState(() => allowCombo = v),
        ),
        const Divider(),
        if (kind == 'price_list') ...[
          const Text(
            'Giá riêng từng mặt hàng',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.label}${l.listPrice > 0 ? '\nGiá thường ${vnd(l.listPrice)}' : ''}',
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: MoneyField(
                      controller: l.controller,
                      label: 'Giá riêng',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bỏ mặt hàng',
                    onPressed: busy
                        ? null
                        : () {
                            setState(() => lines.remove(l));
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => l.controller.dispose(),
                            );
                          },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          ProductPicker(
            client: widget.client,
            onScanning: (v) => setState(() => scanning = v),
            inCart: {for (final l in lines) l.variantId: 1},
            hint: 'Tìm mặt hàng để thêm vào bảng giá',
            maxHeight: 220,
            onPick: (p) {
              final id = '${p['id']}';
              if (lines.any((l) => l.variantId == id)) return;
              if (lines.length >= 100) {
                setState(() => error = 'Một bảng giá tối đa 100 mặt hàng.');
                return;
              }
              setState(() {
                error = '';
                lines.add(
                  _PriceLine(
                    id,
                    '${p['name']} · ${p['size']} · ${p['color']}',
                    intOf(p['price']),
                    0,
                  ),
                );
              });
            },
          ),
        ] else ...[
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'fixed', label: Text('Giảm số tiền')),
              ButtonSegment(value: 'percent', label: Text('Giảm theo %')),
            ],
            selected: {discountType},
            onSelectionChanged: busy
                ? null
                : (s) => setState(() {
                    discountType = s.first;
                    value.clear();
                  }),
          ),
          const SizedBox(height: 8),
          if (discountType == 'percent')
            TextField(
              controller: value,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Phần trăm giảm',
                helperText: 'Từ 0,01% đến 100%, ví dụ 12,5',
                suffixText: '%',
              ),
            )
          else
            MoneyField(
              controller: value,
              label: 'Số tiền giảm',
              onChanged: (_) => setState(() {}),
            ),
          TextField(
            controller: voucher,
            maxLength: 32,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Mã voucher (không bắt buộc)',
              helperText: 'Chữ hoa, số, gạch. Nhân viên nhập mã này khi bán.',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Cho dùng cùng bảng giá riêng'),
            value: allowPriceList,
            onChanged: busy ? null : (v) => setState(() => allowPriceList = v),
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đang áp dụng'),
          value: active,
          onChanged: busy ? null : (v) => setState(() => active = v),
        ),
      ],
    ),
  );
}
