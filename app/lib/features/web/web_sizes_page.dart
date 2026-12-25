import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../sizes/size_rule.dart';
import '../tailoring/tailoring_rule.dart'
    show measurementInput, measurementText;
import 'web_ops_widgets.dart';

/// Bảng quy đổi size theo chiều cao/cân nặng và công cụ gợi ý size cho khách.
class WebSizesPage extends StatefulWidget {
  const WebSizesPage({super.key, required this.api, required this.canEdit});
  final CloudApi api;
  final bool canEdit;
  @override
  State<WebSizesPage> createState() => _WebSizesPageState();
}

class _WebSizesPageState extends State<WebSizesPage> {
  late final client = OpsClient(widget.api);
  final height = TextEditingController(), weight = TextEditingController();
  List<Map<String, Object?>> rows = [], products = [];
  String? selected, advice;
  bool busy = false, adviceIsError = false;
  String error = '';

  Map<String, Object?>? get current {
    for (final r in rows) {
      if ('${r['id']}' == selected) return r;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    height.dispose();
    weight.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      rows = [];
      products = [];
      advice = null;
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/sizes');
      if (mounted) {
        setState(() {
          rows = rowsOf(data);
          products = rowsOf(data, 'products');
          final active = rows.where((r) => r['active'] == 1);
          if (current == null || current!['active'] != 1) {
            selected = active.isEmpty ? null : '${active.first['id']}';
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Map<String, Object?>> bandsOf(Map<String, Object?> row) => [
    for (final b in row['bands'] as List) Map<String, Object?>.from(b as Map),
  ];

  void suggest() {
    try {
      final rule = current;
      if (rule == null) throw StateError('Chọn bảng size đang áp dụng.');
      final result = SizeRule(bandsOf(rule)).suggest(
        measurementInput(height.text, 'height'),
        measurementInput(weight.text, 'weight'),
      );
      setState(() {
        adviceIsError = false;
        advice = result.isEmpty
            ? 'Không có size phù hợp trong bảng này. Nên đo trực tiếp hoặc cho khách thử.'
            : result.length == 1
            ? 'Gợi ý size: ${result.first}'
            : 'Có thể mặc: ${result.join(', ')}. Chọn size theo ý khách.';
      });
    } catch (e) {
      setState(() {
        adviceIsError = true;
        advice = friendlyError(e);
      });
    }
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SizeEditor(client: client, products: products, row: row),
    );
    if (saved == false || !mounted) return;
    if (saved == true) toast(context, 'Đã lưu bảng size.');
    load();
  }

  @override
  Widget build(BuildContext context) {
    final rule = current;
    return PageBody(
      children: [
        PageHeader(
          title: 'Bảng size',
          subtitle: 'Nhập chiều cao, cân nặng của học sinh để gợi ý size. Bảng chỉ để tư vấn, không tự đổi hàng trong hóa đơn.',
          actions: [
            if (widget.canEdit)
              FilledButton.icon(
                onPressed: busy || error.isNotEmpty ? null : () => edit(),
                icon: const Icon(Icons.add),
                label: const Text('Thêm bảng size'),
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
            icon: Icons.straighten_outlined,
            title: 'Chưa có bảng size',
            message: 'Thêm bảng quy đổi chiều cao, cân nặng sang size.',
          )
        else if (rows.isNotEmpty) ...[
          SectionCard(
            title: 'Gợi ý size',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey('rule-$selected-${rows.length}'),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Bảng size'),
                  items: [
                    for (final r in rows)
                      if (r['active'] == 1)
                        DropdownMenuItem(
                          value: '${r['id']}',
                          child: Text(
                            '${r['name']}${r['product_name'] == null ? '' : ' · ${r['product_name']}'}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                  ],
                  onChanged: (v) => setState(() {
                    selected = v;
                    advice = null;
                  }),
                ),
                const SizedBox(height: Gap.sm),
                AdaptiveFormFields(
                  fields: [
                    for (final entry in [
                      (height, 'Chiều cao (cm)'),
                      (weight, 'Cân nặng (kg)'),
                    ])
                      TextField(
                        controller: entry.$1,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(labelText: entry.$2),
                        onChanged: (_) {
                          if (advice != null) setState(() => advice = null);
                        },
                        onSubmitted: (_) => suggest(),
                      ),
                  ],
                  action: FilledButton(
                    onPressed: rule == null ? null : suggest,
                    child: const Text('Gợi ý'),
                  ),
                ),
                if (advice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.sm),
                    child: InlineMessage(
                      advice!,
                      tone: adviceIsError ? Tone.danger : Tone.success,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          AppTable(
            columns: const [
              'Bảng size',
              'Áp dụng cho',
              'Số size',
              'Trạng thái',
            ],
            onRowTap: widget.canEdit ? (i) => edit(rows[i]) : null,
            rows: [
              for (final r in rows)
                [
                  '${r['name']}',
                  '${r['product_name'] ?? 'Mọi sản phẩm'}',
                  '${(r['bands'] as List).length}',
                  r['active'] == 1 ? 'Đang dùng' : 'Đã ngừng',
                ],
            ],
            badge: (c, v) => c == 3
                ? StatusPill(
                    v,
                    tone: v == 'Đang dùng' ? Tone.success : Tone.neutral,
                  )
                : Text(v),
          ),
          if (rule != null) ...[
            const SizedBox(height: Gap.md),
            SectionCard(
              title: 'Chi tiết: ${rule['name']}',
              child: AppTable(
                columns: const ['Size', 'Cao (cm)', 'Nặng (kg)'],
                rows: [
                  for (final b in bandsOf(rule))
                    [
                      '${b['size']}',
                      '${measurementText(intOf(b['height_min']), 'height')} – ${measurementText(intOf(b['height_max']), 'height')}',
                      '${measurementText(intOf(b['weight_min']), 'weight')} – ${measurementText(intOf(b['weight_max']), 'weight')}',
                    ],
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _Band {
  _Band([Map<String, Object?>? band])
    : size = TextEditingController(text: '${band?['size'] ?? ''}'),
      fields = {
        for (final k in [
          'height_min',
          'height_max',
          'weight_min',
          'weight_max',
        ])
          k: TextEditingController(
            text: band == null
                ? ''
                : measurementText(
                    intOf(band[k]),
                    k.startsWith('height') ? 'height' : 'weight',
                  ),
          ),
      };
  final TextEditingController size;
  final Map<String, TextEditingController> fields;

  Map<String, Object?> values() => {
    'size': size.text.trim(),
    for (final e in fields.entries)
      e.key: measurementInput(
        e.value.text,
        e.key.startsWith('height') ? 'height' : 'weight',
      ),
  };

  void dispose() {
    size.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
  }
}

class _SizeEditor extends StatefulWidget {
  const _SizeEditor({required this.client, required this.products, this.row});
  final OpsClient client;
  final List<Map<String, Object?>> products;
  final Map<String, Object?>? row;
  @override
  State<_SizeEditor> createState() => _SizeEditorState();
}

class _SizeEditorState extends State<_SizeEditor> {
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late final bands = widget.row == null
      ? [_Band()]
      : [
          for (final b in widget.row!['bands'] as List)
            _Band(Map<String, Object?>.from(b as Map)),
        ];
  late String? product = widget.row?['product_id'] as String?;
  late bool active = widget.row?['active'] != 0;
  late final ruleId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final pending = PendingSubmission(WebOperation.sizes);
  final requestId = const Uuid().v7();
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    name.dispose();
    for (final b in bands) {
      b.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy || pending.conflict) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Nhập tên bảng size.');
      return;
    }
    final List<Map<String, Object?>> values;
    try {
      values = [for (final b in bands) b.values()];
      SizeRule(values); // kiểm tra trùng size, khoảng số đo trước khi gửi
    } catch (e) {
      setState(() => error = friendlyError(e));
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
        'base_version': widget.row?['updated_at'],
        'base_lww': widget.row?['lww_key'],
        'name': name.text.trim(),
        'product_id': product,
        'active': active,
        'bands': values,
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

  Widget numberField(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label),
  );

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm bảng size' : 'Sửa bảng size',
    width: 760,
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
        onPressed: busy ? null : save,
        child: const Text('Lưu bảng size'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: name,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Tên bảng size'),
        ),
        DropdownButtonFormField<String?>(
          key: ValueKey('product-$product'),
          initialValue: product,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Áp dụng cho sản phẩm'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Mọi sản phẩm')),
            if (product != null &&
                !widget.products.any((p) => p['id'] == product))
              DropdownMenuItem(
                value: product,
                child: Text(
                  '${widget.row?['product_name'] ?? 'Sản phẩm cũ'} (ngừng bán)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            for (final p in widget.products)
              DropdownMenuItem(
                value: '${p['id']}',
                child: Text('${p['name']}', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: busy ? null : (v) => setState(() => product = v),
        ),
        const SizedBox(height: 12),
        const Text(
          'Các size (cao tính bằng cm, nặng tính bằng kg)',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        for (final b in bands)
          Padding(
            key: ObjectKey(b),
            padding: const EdgeInsets.only(top: 14),
            child: AdaptiveFormFields(
              fields: [
                TextField(
                  controller: b.size,
                  maxLength: 30,
                  decoration: const InputDecoration(
                    labelText: 'Size',
                    counterText: '',
                  ),
                ),
                numberField(b.fields['height_min']!, 'Cao từ'),
                numberField(b.fields['height_max']!, 'Cao đến'),
                numberField(b.fields['weight_min']!, 'Nặng từ'),
                numberField(b.fields['weight_max']!, 'Nặng đến'),
              ],
              action: IconButton(
                tooltip: 'Bỏ dòng',
                onPressed: busy || bands.length == 1
                    ? null
                    : () {
                        setState(() => bands.remove(b));
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          b.dispose();
                        });
                      },
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy || bands.length >= 50
                ? null
                : () => setState(() => bands.add(_Band())),
            icon: const Icon(Icons.add),
            label: const Text('Thêm size'),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đang dùng'),
          value: active,
          onChanged: busy ? null : (v) => setState(() => active = v),
        ),
      ],
    ),
  );
}
