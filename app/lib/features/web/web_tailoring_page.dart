import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../tailoring/tailoring_rule.dart' show measurementText;
import 'web_debts_page.dart';
import 'web_invoice_pdf.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';

const _measurements = <String, String>{
  'chest': 'Ngực (cm)',
  'waist': 'Eo (cm)',
  'hips': 'Mông (cm)',
  'shirt_length': 'Dài áo (cm)',
  'trousers_length': 'Dài quần (cm)',
  'shoulder': 'Vai (cm)',
  'height': 'Chiều cao (cm)',
  'weight': 'Cân nặng (kg)',
};
const _steps = ['Mới nhận', 'Đang may', 'May xong', 'Đã giao khách'];

/// Số đo nhập dạng 85,5 → 855 (mm) hoặc 40 kg → 40000 (g).
int? _unit(String text, String field) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  if (v == null || !v.isFinite || v <= 0 || v > 100000) return null;
  return (v * (field == 'weight' ? 1000 : 10)).round();
}

DateTime _todayVN() {
  final d = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime(d.year, d.month, d.day);
}

bool _isCancelled(Map<String, Object?> row) => intOf(row['cancelled']) == 1;

/// Đặt may riêng: nhận đơn kèm tiền cọc, theo dõi may, thu nợ còn lại, giao
/// khách hoặc hủy đơn.
class WebTailoringPage extends StatefulWidget {
  const WebTailoringPage({
    super.key,
    required this.api,
    required this.canSell,
    required this.canCollect,
    required this.canCancel,
  });
  final CloudApi api;
  final bool canSell, canCollect, canCancel;
  @override
  State<WebTailoringPage> createState() => _WebTailoringPageState();
}

class _WebTailoringPageState extends State<WebTailoringPage>
    with WebResultList<WebTailoringPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/tailoring';

  /// '0'–'3' là bước may, 'cancelled' là đơn đã hủy.
  String? status;
  bool lateOnly = false;
  @override
  Map<String, String> get filters => {
    'status': ?status,
    if (lateOnly) 'late': '1',
  };

  Future<void> create() async {
    final done = await showDialog<Map<String, Object?>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TailorDialog(client: client),
    );
    if (done != null && mounted) {
      final change = intOf(done["change"]);
      // Mở luôn đơn vừa lưu để in phiếu cho khách giữ.
      await show(
        '${done['document_id']}',
        notice:
            'Đã nhận đơn may ${DocumentRef(done['code']).number}. Đã thu ${vnd(intOf(done['paid']))}. ${change > 0 ? "Trả lại ${vnd(change)}" : "Còn thu ${vnd(intOf(done['debt']))}"}.',
      );
      if (mounted) await load();
    } else if (mounted) {
      await refreshPage();
    }
  }

  Future<void> detail(String id) async {
    await show(id);
    if (mounted) await refreshPage();
  }

  Future<void> show(String id, {String notice = ''}) => showDialog<void>(
    context: context,
    builder: (_) => _TailorDetail(
      client: client,
      id: id,
      notice: notice,
      canSell: widget.canSell,
      canCollect: widget.canCollect,
      canCancel: widget.canCancel,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 7))
        .toIso8601String()
        .substring(0, 10);
    bool late(Map<String, Object?> r) =>
        !_isCancelled(r) &&
        intOf(r['status']) != 3 &&
        '${r['due_date'] ?? ''}'.isNotEmpty &&
        '${r['due_date']}'.compareTo(today) < 0;
    final shown = [
      for (final r in rows)
        if ((!lateOnly || late(r)) &&
            (status == null ||
                status == (_isCancelled(r) ? 'cancelled' : '${r['status']}')))
          r,
    ];
    return PageBody(
      children: [
        PageHeader(
          title: 'May riêng',
          subtitle:
              'Nhận đơn may theo số đo, thu tiền cọc và theo dõi đến khi giao.',
          actions: [
            if (widget.canSell)
              FilledButton.icon(
                onPressed: busy ? null : create,
                icon: const Icon(Icons.add),
                label: const Text('Nhận đơn may'),
              ),
          ],
        ),
        SectionCard(
          child: Wrap(
            spacing: Gap.md,
            runSpacing: Gap.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 340,
                child: SearchBox(
                  controller: search,
                  hint: 'Số đơn, tên hoặc điện thoại',
                  onChanged: searchChanged,
                  onSubmitted: (_) => load(),
                ),
              ),
              OutlinedButton(
                onPressed: busy ? null : load,
                child: const Text('Tìm'),
              ),
              FilterChip(
                label: const Text('Quá hẹn'),
                selected: lateOnly,
                onSelected: (v) {
                  lateOnly = v;
                  status = null;
                  load();
                },
              ),
              for (final (value, label) in [
                for (var i = 0; i < _steps.length; i++) ('$i', _steps[i]),
                ('cancelled', 'Đã hủy'),
              ])
                FilterChip(
                  label: Text(label),
                  selected: status == value,
                  onSelected: (v) {
                    status = v ? value : null;
                    lateOnly = false;
                    load();
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        pager,
        BusyBar(busy),
        if (error.isNotEmpty) listError,
        if (shown.isEmpty && !busy && error.isEmpty)
          EmptyState(
            icon: Icons.content_cut,
            title: status != null || lateOnly || search.text.isNotEmpty
                ? 'Không có đơn phù hợp'
                : 'Chưa có đơn may',
          )
        else
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  OperationRow(
                    title: Text(
                      '${DocumentRef(shown[i]['code']).title} · ${shown[i]['customer_name']}',
                    ),
                    subtitle: Text(
                      '${DocumentRef(shown[i]['code']).recognized ? '${DocumentRef(shown[i]['code']).context}\n' : ''}Hẹn ${formatDate(shown[i]['due_date'])} · tổng ${vnd(intOf(shown[i]['total']))}',
                    ),
                    trailing: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (late(shown[i]))
                          const StatusPill('Quá hẹn', tone: Tone.danger),
                        if (intOf(shown[i]['debt']) > 0)
                          StatusPill(
                            'Còn ${vnd(intOf(shown[i]['debt']))}',
                            tone: Tone.warning,
                          ),
                        if (_isCancelled(shown[i]))
                          const StatusPill('Đã hủy', tone: Tone.neutral)
                        else
                          StatusPill(
                            _steps[intOf(shown[i]['status']).clamp(0, 3)],
                            tone: intOf(shown[i]['status']) == 3
                                ? Tone.success
                                : intOf(shown[i]['status']) == 2
                                ? Tone.info
                                : Tone.neutral,
                          ),
                      ],
                    ),
                    onTap: () => detail('${shown[i]['id']}'),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TailorDetail extends StatefulWidget {
  const _TailorDetail({
    required this.client,
    required this.id,
    required this.canSell,
    required this.canCollect,
    required this.canCancel,
    this.notice = '',
  });
  final OpsClient client;
  final String id, notice;
  final bool canSell, canCollect, canCancel;
  @override
  State<_TailorDetail> createState() => _TailorDetailState();
}

class _TailorDetailState extends State<_TailorDetail> {
  Map<String, Object?>? data;
  String error = '';
  late String notice = widget.notice;
  bool printing = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {
      // Đơn vừa đổi thì số tiền trong lời báo lúc lưu không còn đúng.
      if (data != null) notice = '';
      data = null;
      error = '';
    });
    try {
      final d = await widget.client.get('/web/tailoring', {'id': widget.id});
      final order = d['order'];
      if (order is! Map || order['id'] != widget.id) {
        throw const FormatException();
      }
      final tailoring = order['tailoring'];
      if (tailoring is! Map ||
          tailoring['measurements'] is! Map ||
          tailoring['option_labels'] is! List ||
          d['cancellation'] is! Map?) {
        throw const FormatException();
      }
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  int get status {
    var s = 0;
    const types = ['TAILOR_SEWING', 'TAILOR_READY', 'TAILOR_DELIVERED'];
    for (final e in rowsOf(data!, 'events')) {
      s = [
        s,
        types.indexOf('${e['type']}') + 1,
      ].reduce((a, b) => a > b ? a : b);
    }
    return s;
  }

  Future<void> advance(int next) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OrderEventDialog(
        client: widget.client,
        operation: WebOperation.advance,
        documentId: widget.id,
        nextStatus: next,
        title: 'Chuyển sang: ${_steps[next]}',
        initialNote: _steps[next],
      ),
    );
    if (mounted && ok != false) await load();
  }

  Future<void> cancel(Map<String, Object?> order) async {
    final done = await showDialog<Object>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CancelTailorDialog(
        client: widget.client,
        order: order,
        step: _steps[status],
      ),
    );
    if (!mounted || done == false) return;
    if (done is Map<String, Object?>) {
      final refund = intOf(done['refund']), kept = intOf(done['kept']);
      toast(
        context,
        'Đã hủy đơn may ${DocumentRef(order['code']).number}. '
        '${refund > 0 ? 'Trả lại khách ${vnd(refund)}.' : 'Không trả lại tiền.'}'
        '${kept > 0 ? ' Cửa hàng giữ ${vnd(kept)}.' : ''}',
      );
    }
    await load();
  }

  Future<void> printSlip(String id) async {
    if (printing) return;
    setState(() {
      printing = true;
      error = '';
    });
    try {
      final slip = await widget.client.get('/web/invoices', {'id': id});
      final document = slip['document'];
      if (document is! Map || document['id'] != id) {
        throw const FormatException();
      }
      if (mounted) await showWebInvoicePdf(context, widget.client, slip);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    // Tải chi tiết lỗi vẫn phải thấy đơn đã lưu, nếu không dễ nhập lại lần nữa.
    final saved = notice.isEmpty
        ? null
        : InlineMessage(notice, tone: Tone.success);
    if (d == null) {
      return OpsDialog(
        title: 'Đơn may',
        busy: error.isEmpty,
        error: error,
        actions: [
          if (error.isNotEmpty)
            FilledButton(onPressed: load, child: const Text('Thử lại')),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
        child: saved ?? const SizedBox(height: 60),
      );
    }
    final order = Map<String, Object?>.from(d['order'] as Map);
    final tailoring = Map<String, Object?>.from(order['tailoring'] as Map);
    final m = Map<String, Object?>.from(tailoring['measurements'] as Map);
    final current = status, debt = intOf(order['debt']);
    final cancelled = switch (d['cancellation']) {
      final Map c => Map<String, Object?>.from(c),
      _ => null,
    };
    return OpsDialog(
      title: DocumentRef(order['code']).title,
      width: 640,
      error: error,
      actions: [
        if (widget.canSell)
          OutlinedButton.icon(
            onPressed: printing
                ? null
                : () => printSlip('${cancelled?['document_id'] ?? widget.id}'),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: Text(cancelled == null ? 'In phiếu may' : 'In phiếu hủy'),
          ),
        if (widget.canCollect && debt > 0)
          OutlinedButton(
            onPressed: () async {
              await showCollectDialog(
                context,
                widget.client,
                '${order['customer_id']}',
                '${order['customer_name']}',
                onlyDocument: widget.id,
              );
              await load();
            },
            child: const Text('Thu tiền'),
          ),
        if (widget.canCancel && cancelled == null && current < 3)
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => cancel(order),
            child: const Text('Hủy đơn'),
          ),
        if (cancelled == null && current < 3)
          FilledButton(
            onPressed: () => advance(current + 1),
            child: Text('Chuyển sang: ${_steps[current + 1]}'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?saved,
          DocumentIdentity(DocumentRef(order['code'])),
          if (cancelled != null) ...[
            InlineMessage(
              'Đơn may này đã hủy khi đang ở bước ${_steps[current]}.',
              tone: Tone.warning,
            ),
            KeyValue(
              'Hủy lúc',
              '${dayText(cancelled['created_at'])} · ${cancelled['user_name'] ?? ''}',
            ),
            KeyValue('Lý do hủy', '${cancelled['reason']}'),
            KeyValue(
              'Trả lại khách',
              '${vnd(intOf(cancelled['refund']))}'
                  '${switch (cancelled['method']) {
                    'bank' => ' · chuyển khoản',
                    'cash' => ' · tiền mặt',
                    _ => '',
                  }}',
              bold: true,
            ),
            if (intOf(cancelled['kept']) > 0)
              KeyValue('Cửa hàng giữ lại', vnd(intOf(cancelled['kept']))),
            if (intOf(cancelled['debt_cleared']) > 0)
              KeyValue('Nợ đã xóa', vnd(intOf(cancelled['debt_cleared']))),
            KeyValue('Phiếu hủy', DocumentRef(cancelled['code']).summary),
            const Divider(height: 24),
          ] else ...[
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  StatusPill(
                    _steps[i],
                    tone: i == current ? Tone.info : Tone.neutral,
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          KeyValue(
            'Khách hàng',
            '${order['customer_name']} · ${order['phone']}',
          ),
          KeyValue('Ngày nhận', dayText(order['issued_at'])),
          KeyValue('Hẹn trả', formatDate(tailoring['due_date'])),
          KeyValue('Bảng phụ thu', '${tailoring['rule_name']}'),
          KeyValue('Phụ thu mỗi bộ', vnd(intOf(tailoring['per_unit_fee']))),
          if ((tailoring['option_labels'] as List).isNotEmpty)
            KeyValue(
              'Yêu cầu',
              (tailoring['option_labels'] as List).join(', '),
            ),
          if ('${tailoring['notes'] ?? ''}'.isNotEmpty)
            KeyValue('Ghi chú', '${tailoring['notes']}'),
          const Divider(height: 24),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              for (final e in _measurements.entries)
                Text(
                  '${e.value.split(' (').first}: ${measurementText(intOf(m[e.key]), e.key)}'
                  '${e.key == 'weight' ? ' kg' : ' cm'}',
                ),
            ],
          ),
          const Divider(height: 24),
          for (final l in rowsOf(d, 'lines'))
            KeyValue(
              '${l['name']} ${l['color']} × ${l['quantity']}',
              vnd(intOf(l['unit_price']) * intOf(l['quantity'])),
            ),
          KeyValue('Tổng đơn', vnd(intOf(order['total'])), bold: true),
          for (final p in rowsOf(d, 'payments'))
            KeyValue(
              '${p['note'] ?? 'Thu tiền'} · ${dayText(p['created_at'])}',
              vnd(intOf(p['amount'])),
            ),
          if (debt > 0) KeyValue('Còn phải thu', vnd(debt), bold: true),
          const Divider(height: 24),
          for (final e in rowsOf(d, 'events'))
            if (e['type'] != 'CANCELLED')
              KeyValue(dayText(e['created_at']), '${e['reason']}'),
        ],
      ),
    );
  }
}

/// Hủy đơn may: nhân viên nhập số tiền trả lại, phần còn lại cửa hàng giữ.
/// Trả về kết quả của máy chủ, `false` khi không đổi gì, `null` khi cần tải lại.
class _CancelTailorDialog extends StatefulWidget {
  const _CancelTailorDialog({
    required this.client,
    required this.order,
    required this.step,
  });
  final OpsClient client;
  final Map<String, Object?> order;
  final String step;
  @override
  State<_CancelTailorDialog> createState() => _CancelTailorDialogState();
}

class _CancelTailorDialogState extends State<_CancelTailorDialog> {
  final amount = TextEditingController(), reason = TextEditingController();
  final requestId = const Uuid().v7();
  final submission = PendingSubmission(WebOperation.cancelTailor);
  late final int debt = intOf(widget.order['debt']);
  late final int paid = intOf(widget.order['total']) - debt;
  String method = 'cash', error = '';
  bool busy = false;

  /// Khách chưa trả gì thì không có gì để hỏi. Ngược lại phải nhập rõ, kể cả 0.
  int? get refund => paid == 0
      ? 0
      : amount.text.trim().isEmpty
      ? null
      : parseVnd(amount.text);

  @override
  void dispose() {
    amount.dispose();
    reason.dispose();
    super.dispose();
  }

  void fill(int value) => setState(() {
    amount.text = groupedVnd(value);
    error = '';
  });

  Future<void> save() async {
    if (busy) return;
    final back = refund, why = reason.text.trim();
    final problem = back == null
        ? 'Nhập số tiền trả lại khách. Nhập 0 nếu không trả.'
        : back > paid
        ? 'Khách mới trả ${vnd(paid)}, không trả lại nhiều hơn số đó.'
        : why.isEmpty
        ? 'Nhập lý do hủy đơn.'
        : '';
    setState(() => error = problem);
    if (problem.isNotEmpty) return;
    setState(() => busy = true);
    try {
      final result = await submission.post(widget.client, {
        'action': 'cancel',
        'id': requestId,
        'document_id': widget.order['id'],
        'refund': back,
        'method': method,
        'reason': why,
        'expected_paid': paid,
      });
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = submission.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final back = refund;
    final over = back != null && back > paid;
    return OpsDialog(
      title: 'Hủy đơn may ${DocumentRef(widget.order['code']).number}',
      width: 480,
      busy: busy,
      error: error,
      unconfirmed: submission.pending,
      retry: submission.conflict ? null : save,
      retryLabel: 'Thử hủy lại',
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => Navigator.pop(context, submission.closed),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: busy || over || submission.stale ? null : save,
          child: Text(
            back == null || over
                ? 'Hủy đơn'
                : back > 0
                ? 'Hủy và trả ${vnd(back)}'
                : paid > 0
                ? 'Hủy, không trả tiền'
                : 'Hủy đơn',
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KeyValue('Khách hàng', '${widget.order['customer_name']}'),
          KeyValue('Đang ở bước', widget.step),
          KeyValue('Khách đã trả', vnd(paid), bold: true),
          if (debt > 0) KeyValue('Nợ sẽ xóa', vnd(debt)),
          if (paid > 0) ...[
            const SizedBox(height: 12),
            MoneyField(
              controller: amount,
              label: 'Số tiền trả lại khách',
              onChanged: (_) => setState(() => error = ''),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: Text('Trả hết ${vnd(paid)}'),
                  onPressed: () => fill(paid),
                ),
                ActionChip(
                  label: const Text('Không trả'),
                  onPressed: () => fill(0),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (over)
              InlineMessage(
                'Khách mới trả ${vnd(paid)}, không trả lại nhiều hơn số đó.',
                tone: Tone.danger,
              )
            else if (back != null)
              KeyValue('Cửa hàng giữ lại', vnd(paid - back), bold: true),
            if (back != null && back > 0 && !over) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: method,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Trả lại bằng'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
                  DropdownMenuItem(value: 'bank', child: Text('Chuyển khoản')),
                ],
                onChanged: (v) => setState(() => method = v ?? 'cash'),
              ),
            ],
          ],
          const SizedBox(height: 12),
          TextField(
            controller: reason,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Lý do hủy',
              hintText: 'Khách đổi ý, nhập nhầm...',
            ),
          ),
          const Text(
            'Hủy xong không mở lại được đơn này. Tồn kho giữ nguyên vì đơn may không trừ kho.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _TailorDialog extends StatefulWidget {
  const _TailorDialog({required this.client});
  final OpsClient client;
  @override
  State<_TailorDialog> createState() => _TailorDialogState();
}

class _TailorDialogState extends State<_TailorDialog> {
  List<Map<String, Object?>> rules = [];
  Map<String, Object?>? rule;
  final lines = <Map<String, Object?>>[];
  final quantities = <String, int>{};
  final controllers = {
    for (final k in _measurements.keys) k: TextEditingController(),
  };
  final selected = <String>{};
  final customer = CustomerChoice();
  final notes = TextEditingController();
  final deposit = TextEditingController();
  final requestId = const Uuid().v7();
  final submission = PendingSubmission(WebOperation.tailor);
  bool scanning = false;
  String method = 'cash', error = '';
  bool busy = true;
  late DateTime due = _todayVN().add(const Duration(days: 7));

  @override
  void initState() {
    super.initState();
    loadRules();
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    notes.dispose();
    deposit.dispose();
    super.dispose();
  }

  Future<void> loadRules() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await widget.client.get('/web/tailoring', {'rules': '1'});
      rules = rowsOf(data);
      rule = rules.firstOrNull;
      if (rules.isEmpty) {
        error = 'Chưa có bảng phụ thu may. Chủ cửa hàng tạo ở Cài đặt › Phụ thu may trước.';
      }
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map<String, Object?> get config =>
      Map<String, Object?>.from(rule!['config'] as Map);

  int get fee {
    if (rule == null) return 0;
    final c = config;
    var amount = intOf(c['base_fee']);
    final rates = Map<String, Object?>.from(c['rates'] as Map);
    for (final e in rates.entries) {
      final r = Map<String, Object?>.from(e.value as Map);
      final v = _unit(controllers[e.key]?.text ?? '', e.key) ?? 0;
      final excess = v > intOf(r['threshold']) ? v - intOf(r['threshold']) : 0;
      amount +=
          ((excess + intOf(r['step']) - 1) ~/ intOf(r['step'])) *
          intOf(r['amount']);
    }
    final options = Map<String, Object?>.from(c['options'] as Map);
    for (final key in selected) {
      amount += intOf((options[key] as Map)['amount']);
    }
    return amount;
  }

  int get total => lines.fold(
    0,
    (n, l) => n + (intOf(l['price']) + fee) * (quantities['${l['id']}'] ?? 1),
  );

  int get excess => parseVnd(deposit.text) - total;
  bool get overpaidBank => method == 'bank' && excess > 0;

  Future<void> save() async {
    if (busy || scanning || overpaidBank) return;
    final m = <String, int>{};
    for (final e in _measurements.entries) {
      final v = _unit(controllers[e.key]!.text, e.key);
      if (v == null) {
        setState(() => error = 'Nhập đủ số đo: ${e.value}.');
        return;
      }
      m[e.key] = v;
    }
    if (lines.isEmpty) {
      setState(() => error = 'Chọn mẫu sản phẩm cần may.');
      return;
    }
    if (customer.isEmpty) {
      setState(() => error = 'Chọn hoặc nhập tên khách.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await submission.post(widget.client, {
        'id': requestId,
        'rule_id': rule!['id'],
        'items': [
          for (final l in lines)
            {
              'variant_id': '${l['id']}',
              'quantity': quantities['${l['id']}'] ?? 1,
            },
        ],
        'measurements': m,
        'options': selected.toList(),
        'due_date': due.toIso8601String().substring(0, 10),
        'notes': notes.text.trim(),
        if (customer.id != null) 'customer_id': customer.id,
        if (customer.id == null) ...{
          'customer_name': customer.name.trim(),
          'phone': customer.phone.trim(),
        },
        'received': parseVnd(deposit.text),
        'method': method,
        'expected_total': total,
      });
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = submission.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = rule == null
        ? <String, Object?>{}
        : Map<String, Object?>.from(config['options'] as Map);
    return OpsDialog(
      title: 'Nhận đơn may riêng',
      width: 720,
      busy: busy,
      unconfirmed: submission.pending,
      retry: submission.conflict ? null : save,
      error: error,
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        if (rule == null && !busy)
          FilledButton(onPressed: loadRules, child: const Text('Thử lại'))
        else
          FilledButton(
            onPressed: busy || scanning || rule == null || overpaidBank
                ? null
                : save,
            child: const Text('Xác nhận đơn may'),
          ),
      ],
      child: rule == null
          ? const SizedBox(height: 40)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomerPicker(
                  client: widget.client,
                  choice: customer,
                  required: true,
                  onChanged: () => setState(() {}),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Mẫu sản phẩm',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                ProductPicker(
                  client: widget.client,
                  maxHeight: 160,
                  inCart: {for (final l in lines) "${l['id']}": 1},
                  onScanning: (v) => setState(() => scanning = v),
                  onPick: (r) => setState(() {
                    if (lines.every((l) => l['id'] != r['id'])) {
                      lines.add(r);
                      quantities['${r['id']}'] = 1;
                    }
                  }),
                ),
                for (final l in lines)
                  OperationRow(
                    title: Text('${l['name']} · ${l['size']}/${l['color']}'),
                    subtitle: Text(
                      '${vnd(intOf(l['price']))} + phụ thu ${vnd(fee)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QuantityStepper(
                          name: '${l['name']} · ${l['size']}/${l['color']}',
                          value: quantities['${l['id']}'] ?? 1,
                          onChanged: (v) =>
                              setState(() => quantities['${l['id']}'] = v),
                        ),
                        IconButton(
                          tooltip: 'Bỏ dòng',
                          onPressed: () => setState(() {
                            lines.remove(l);
                            quantities.remove('${l['id']}');
                          }),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 24),
                DropdownButtonFormField<String>(
                  initialValue: '${rule!['id']}',
                  decoration: const InputDecoration(labelText: 'Bảng phụ thu'),
                  items: [
                    for (final r in rules)
                      DropdownMenuItem(
                        value: '${r['id']}',
                        child: Text('${r['name']}'),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    rule = rules.firstWhere((r) => r['id'] == v);
                    selected.clear();
                  }),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Số đo',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final e in _measurements.entries)
                      SizedBox(
                        width: 150,
                        child: TextField(
                          controller: controllers[e.key],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: e.value,
                            isDense: true,
                          ),
                        ),
                      ),
                  ],
                ),
                if (options.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Yêu cầu thêm',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final e in options.entries)
                        FilterChip(
                          label: Text(
                            '${(e.value as Map)['label']} (+${vnd(intOf((e.value as Map)['amount']))})',
                          ),
                          selected: selected.contains(e.key),
                          onSelected: (v) => setState(() {
                            v ? selected.add(e.key) : selected.remove(e.key);
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Hẹn trả'),
                        subtitle: Text(
                          '${due.day.toString().padLeft(2, '0')}/${due.month.toString().padLeft(2, '0')}/${due.year}',
                        ),
                        trailing: const Icon(Icons.calendar_today_outlined),
                        onTap: () async {
                          final today = _todayVN();
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: due.isBefore(today) ? today : due,
                            currentDate: today,
                            firstDate: today,
                            lastDate: today.add(const Duration(days: 365)),
                          );
                          if (mounted && picked != null) {
                            setState(() => due = picked);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextField(
                        controller: notes,
                        maxLength: 4000,
                        decoration: const InputDecoration(
                          labelText: 'Ghi chú may',
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                KeyValue('Tổng đơn may', vnd(total), bold: true),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth < 410
                        ? box.maxWidth
                        : (box.maxWidth - 12) / 2;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: width,
                          child: MoneyField(
                            controller: deposit,
                            label: 'Tiền cọc / đã thu',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),

                        SizedBox(
                          width: width,
                          child: DropdownButtonFormField<String>(
                            initialValue: method,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Hình thức',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'cash',
                                child: Text('Tiền mặt'),
                              ),
                              DropdownMenuItem(
                                value: 'bank',
                                child: Text('Chuyển khoản'),
                              ),
                            ],
                            onChanged: (v) =>
                                setState(() => method = v ?? 'cash'),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                if (overpaidBank)
                  Text(
                    'Tiền chuyển khoản vượt tổng đơn may ${vnd(excess)}.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                else if (excess > 0)
                  KeyValue('Tiền trả lại khách', vnd(excess), bold: true)
                else
                  KeyValue('Còn phải thu khi nhận hàng', vnd(-excess)),
              ],
            ),
    );
  }
}
