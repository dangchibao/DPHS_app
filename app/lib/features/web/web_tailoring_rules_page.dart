import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/widgets.dart';
import '../tailoring/tailoring_rule.dart'
    show measurementInput, measurementLabels, measurementText;
import 'web_ops_widgets.dart';

String _unit(String field) => field == 'weight' ? 'kg' : 'cm';

/// Bảng phụ thu may: phí cơ bản, phụ thu khi số đo vượt mức, yêu cầu may thêm.
class WebTailoringRulesPage extends StatefulWidget {
  const WebTailoringRulesPage({
    super.key,
    required this.api,
    required this.canEdit,
  });
  final CloudApi api;
  final bool canEdit;
  @override
  State<WebTailoringRulesPage> createState() => _WebTailoringRulesPageState();
}

class _WebTailoringRulesPageState extends State<WebTailoringRulesPage> {
  late final client = OpsClient(widget.api);
  List<Map<String, Object?>> rows = [];
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/tailoring-rules');
      if (mounted) setState(() => rows = rowsOf(data));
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
      builder: (_) => _RuleEditor(client: client, row: row),
    );
    if (saved == true && mounted) {
      toast(context, 'Đã lưu bảng phụ thu. Áp dụng cho đơn may từ bây giờ.');
      load();
    }
  }

  String summary(Map<String, Object?> r) {
    final c = Map<String, Object?>.from(r['config'] as Map);
    final rates = (c['rates'] as Map).length,
        options = (c['options'] as Map).length;
    return 'Phí cơ bản ${vnd(intOf(c['base_fee']))} · $rates mức số đo · $options yêu cầu thêm';
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Bảng phụ thu may',
        subtitle: 'Cách tính tiền công may: phí cơ bản, phụ thu khi số đo vượt mức và các yêu cầu thêm (đáp, lai...).',
        actions: [
          if (widget.canEdit)
            FilledButton.icon(
              onPressed: busy ? null : () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Thêm bảng phụ thu'),
            ),
        ],
      ),
      BusyBar(busy),
      if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
      if (rows.isEmpty && !busy && error.isEmpty)
        const EmptyState(
          icon: Icons.content_cut_outlined,
          title: 'Chưa có bảng phụ thu may',
          message: 'Cần ít nhất một bảng đang dùng để nhận đơn may riêng.',
        )
      else
        AppTable(
          columns: const ['Bảng phụ thu', 'Nội dung', 'Trạng thái'],
          onRowTap: widget.canEdit ? (i) => edit(rows[i]) : null,
          rows: [
            for (final r in rows)
              [
                '${r['name']}',
                summary(r),
                r['active'] == 1 ? 'Đang dùng' : 'Đã ngừng',
              ],
          ],
          badge: (c, v) => c == 2
              ? StatusPill(
                  v,
                  tone: v == 'Đang dùng' ? Tone.success : Tone.neutral,
                )
              : Text(v),
        ),
    ],
  );
}

class _Rate {
  _Rate(this.field, Map<String, Object?>? rate)
    : threshold = TextEditingController(
        text: rate == null
            ? ''
            : measurementText(
                intOf(rate['threshold']),
                field == 'weight' ? 'weight' : 'height',
              ),
      ),
      step = TextEditingController(
        text: rate == null
            ? ''
            : measurementText(
                intOf(rate['step']),
                field == 'weight' ? 'weight' : 'height',
              ),
      ),
      amount = TextEditingController(
        text: rate == null ? '' : '${rate['amount']}',
      );
  String field;
  final TextEditingController threshold, step, amount;
  void dispose() {
    threshold.dispose();
    step.dispose();
    amount.dispose();
  }
}

class _Option {
  _Option(this.key, String label, int amount)
    : label = TextEditingController(text: label),
      amount = TextEditingController(text: amount > 0 ? '$amount' : '');
  final String key;
  final TextEditingController label, amount;
  void dispose() {
    label.dispose();
    amount.dispose();
  }
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({required this.client, this.row});
  final OpsClient client;
  final Map<String, Object?>? row;
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late final Map<String, Object?> cfg = Map<String, Object?>.from(
    (widget.row?['config'] as Map?) ?? const {},
  );
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late final baseFee = TextEditingController(
    text: intOf(cfg['base_fee']) > 0 ? '${cfg['base_fee']}' : '',
  );
  late final rates = [
    for (final e in ((cfg['rates'] as Map?) ?? const {}).entries)
      _Rate('${e.key}', Map<String, Object?>.from(e.value as Map)),
  ];
  late final options = [
    for (final e in ((cfg['options'] as Map?) ?? const {}).entries)
      _Option(
        '${e.key}',
        '${(e.value as Map)['label']}',
        intOf((e.value as Map)['amount']),
      ),
  ];
  late bool active = widget.row?['active'] != 0;
  late final ruleId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final requestId = const Uuid().v7();
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    name.dispose();
    baseFee.dispose();
    for (final r in rates) {
      r.dispose();
    }
    for (final o in options) {
      o.dispose();
    }
    super.dispose();
  }

  String kindOf(String field) => field == 'weight' ? 'weight' : 'height';

  Future<void> save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Nhập tên bảng phụ thu.');
      return;
    }
    final Map<String, Object?> config;
    try {
      final rateMap = <String, Object?>{};
      for (final r in rates) {
        if (rateMap.containsKey(r.field)) {
          throw ArgumentError(
            'Mỗi số đo chỉ có một mức phụ thu: ${measurementLabels[r.field]}.',
          );
        }
        rateMap[r.field] = {
          'threshold': r.threshold.text.trim().isEmpty
              ? 0
              : measurementInput(r.threshold.text, kindOf(r.field)),
          'step': measurementInput(r.step.text, kindOf(r.field)),
          'amount': parseVnd(r.amount.text),
        };
      }
      final optionMap = <String, Object?>{};
      for (final o in options) {
        if (o.label.text.trim().isEmpty) {
          throw ArgumentError('Nhập tên cho mỗi yêu cầu may thêm.');
        }
        optionMap[o.key] = {
          'label': o.label.text.trim(),
          'amount': parseVnd(o.amount.text),
        };
      }
      config = {
        'base_fee': parseVnd(baseFee.text),
        'rates': rateMap,
        'options': optionMap,
      };
    } catch (e) {
      setState(() => error = friendlyError(e));
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await widget.client.post('/web/tailoring-rules', {
        'id': requestId,
        'rule_id': ruleId,
        'update': widget.row != null,
        'name': name.text.trim(),
        'active': active,
        'config': config,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm bảng phụ thu may' : 'Sửa bảng phụ thu',
    width: 720,
    busy: busy,
    error: error,
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, false),
        child: const Text('Hủy'),
      ),
      FilledButton(onPressed: busy ? null : save, child: const Text('Lưu')),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InlineMessage(
          'Đơn may đã nhận giữ nguyên số tiền cũ; thay đổi chỉ áp dụng cho đơn mới.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: name,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Tên bảng phụ thu'),
        ),
        MoneyField(controller: baseFee, label: 'Phí may cơ bản mỗi sản phẩm'),
        const SizedBox(height: 12),
        const Text(
          'Phụ thu khi số đo vượt mức',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const Text(
          'Ví dụ: ngực vượt 80 cm thì cứ mỗi 1 cm vượt thu thêm 5.000 đ.',
        ),
        for (final r in rates)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(r),
                    initialValue: r.field,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Số đo'),
                    items: [
                      for (final e in measurementLabels.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setState(() => r.field = v ?? r.field),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: TextField(
                      controller: r.threshold,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Vượt mức (${_unit(r.field)})',
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: TextField(
                      controller: r.step,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Mỗi bậc (${_unit(r.field)})',
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: MoneyField(
                      controller: r.amount,
                      label: 'Thu thêm',
                      helper: '',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ mức',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          rates.remove(r);
                          r.dispose();
                        }),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy || rates.length >= measurementLabels.length
                ? null
                : () => setState(() {
                    final used = rates.map((r) => r.field).toSet();
                    rates.add(
                      _Rate(
                        measurementLabels.keys.firstWhere(
                          (k) => !used.contains(k),
                        ),
                        null,
                      ),
                    );
                  }),
            icon: const Icon(Icons.add),
            label: const Text('Thêm mức số đo'),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Yêu cầu may thêm (tính tiền cố định)',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: o.label,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Yêu cầu',
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MoneyField(
                    controller: o.amount,
                    label: 'Thu thêm',
                    helper: '',
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ yêu cầu',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          options.remove(o);
                          o.dispose();
                        }),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: busy || options.length >= 20
                ? null
                : () => setState(
                    () => options.add(
                      _Option('opt-${const Uuid().v7().substring(24)}', '', 0),
                    ),
                  ),
            icon: const Icon(Icons.add),
            label: const Text('Thêm yêu cầu'),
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
