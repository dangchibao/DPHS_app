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
    if (busy) return;
    setState(() {
      rows = [];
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
    if (saved == false || !mounted) return;
    if (saved == true) {
      toast(context, 'Đã lưu bảng phụ thu. Áp dụng cho đơn may từ bây giờ.');
    }
    load();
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
              onPressed: busy || error.isNotEmpty ? null : () => edit(),
              icon: const Icon(Icons.add),
              label: const Text('Thêm bảng phụ thu'),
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
          icon: Icons.content_cut_outlined,
          title: 'Chưa có bảng phụ thu may',
          message: 'Cần ít nhất một bảng đang dùng để nhận đơn may riêng.',
        )
      else if (rows.isNotEmpty)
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
        text: rate == null ? '' : groupedVnd(intOf(rate['amount'])),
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
      amount = TextEditingController(
        text: amount > 0 ? groupedVnd(amount) : '',
      );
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
    text: intOf(cfg['base_fee']) > 0 ? groupedVnd(intOf(cfg['base_fee'])) : '',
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
  final pending = PendingSubmission(WebOperation.tailoringRules);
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
    if (busy || pending.conflict) return;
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
      await pending.post(widget.client, {
        'id': requestId,
        'rule_id': ruleId,
        'update': widget.row != null,
        'base_lww': widget.row?['lww_key'],
        'name': name.text.trim(),
        'active': active,
        'config': config,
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

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm bảng phụ thu may' : 'Sửa bảng phụ thu',
    width: 720,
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
        child: const Text('Lưu bảng phụ thu'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InlineMessage(
          'Thay đổi chỉ áp dụng cho đơn mới. Đơn đã nhận giữ nguyên số tiền cũ.',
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
            key: ObjectKey(r),
            padding: const EdgeInsets.only(top: 14),
            child: AdaptiveFormFields(
              fields: [
                DropdownButtonFormField<String>(
                  initialValue: r.field,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Số đo'),
                  items: [
                    for (final e in measurementLabels.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (v) => setState(() => r.field = v ?? r.field),
                ),
                for (final input in [
                  (r.threshold, 'Vượt mức'),
                  (r.step, 'Mỗi bậc'),
                ])
                  TextField(
                    controller: input.$1,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: '${input.$2} (${_unit(r.field)})',
                    ),
                  ),
                MoneyField(controller: r.amount, label: 'Thu thêm'),
              ],
              action: IconButton(
                tooltip: 'Bỏ mức',
                icon: const Icon(Icons.close),
                onPressed: busy
                    ? null
                    : () {
                        setState(() => rates.remove(r));
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          r.dispose();
                        });
                      },
              ),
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
            key: ObjectKey(o),
            padding: const EdgeInsets.only(top: 14),
            child: AdaptiveFormFields(
              fields: [
                TextField(
                  controller: o.label,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Yêu cầu',
                    counterText: '',
                  ),
                ),
                MoneyField(controller: o.amount, label: 'Thu thêm'),
              ],
              action: IconButton(
                tooltip: 'Bỏ yêu cầu',
                icon: const Icon(Icons.close),
                onPressed: busy
                    ? null
                    : () {
                        setState(() => options.remove(o));
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          o.dispose();
                        });
                      },
              ),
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
