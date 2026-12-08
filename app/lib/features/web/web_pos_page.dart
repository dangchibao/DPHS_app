import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../settings/bank_account.dart';
import '../settings/bank_account_page.dart' show BankTransferDetails;
import 'web_combos_page.dart';
import 'web_invoice_pdf.dart';
import 'web_ops_widgets.dart';

class _CartLine {
  _CartLine(this.row, this.quantity);
  final Map<String, Object?> row;
  int quantity;
  String get variantId => '${row['id']}';
  int get price => intOf(row['price']);
  int get free =>
      intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
}

/// Bán hàng tại quầy trên Web: chọn hàng, khách, giảm giá, thu tiền, in hóa đơn.
/// Nếu có [reservationId] thì đây là giao hàng đã giữ cho khách.
class WebPosPage extends StatefulWidget {
  const WebPosPage({
    super.key,
    required this.api,
    this.reservationId,
    this.onDelivered,
  });
  final CloudApi api;
  final String? reservationId;
  final VoidCallback? onDelivered;
  @override
  State<WebPosPage> createState() => _WebPosPageState();
}

class _WebPosPageState extends State<WebPosPage> {
  late final client = OpsClient(widget.api);
  final cart = <_CartLine>[];
  final customer = CustomerChoice();
  final discount = TextEditingController();
  final received = TextEditingController();
  String method = 'cash', error = '';
  BankAccount? bankAccount;
  bool busy = false, receivedTouched = false;
  String requestId = const Uuid().v7();
  Key pickerKey = UniqueKey();
  final voucher = TextEditingController();
  List<Map<String, Object?>> rules = [], comboRules = [];
  final comboGroups = <ComboChoice>[];
  // Bán lẻ / theo học sinh / tập thể cho trường.
  String saleMode = 'retail';
  Map<String, Object?>? student;
  String? schoolId;
  List<Map<String, Object?>> schools = [];
  String? priceListId, promotionId;
  Map<String, Object?>? quote;
  String ruleError = '';
  Timer? quoteTimer;
  int quoteTicket = 0;

  @override
  void initState() {
    super.initState();
    loadRules();
    if (widget.reservationId != null) loadReservation();
  }

  @override
  void dispose() {
    quoteTimer?.cancel();
    voucher.dispose();
    discount.dispose();
    received.dispose();
    super.dispose();
  }

  Future<void> loadReservation() async {
    setState(() => busy = true);
    try {
      final data = await client.get('/web/reservations', {
        'id': widget.reservationId!,
      });
      final doc = Map<String, Object?>.from(data['document'] as Map);
      if (doc['state'] != 'active' || doc['own'] != true) {
        throw StateError(
          'Phiếu giữ hàng không còn hiệu lực hoặc do máy khác lập.',
        );
      }
      customer
        ..id = doc['customer_id'] as String?
        ..name = '${doc['customer_name']}'
        ..phone = '${doc['customer_phone']}';
      for (final l in rowsOf(data, 'lines')) {
        cart.add(
          _CartLine({
            'id': l['variant_id'],
            'name': l['name'],
            'size': l['size'],
            'color': l['color'],
            'price': l['unit_price'],
            'device_quantity': 1 << 30,
            'reserved_quantity': 0,
          }, intOf(l['quantity'])),
        );
      }
      syncReceived();
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> loadRules() async {
    try {
      final data = await client.get('/web/rules');
      if (mounted) {
        setState(() => rules = [for (final r in rowsOf(data)) r]);
      }
    } catch (_) {
      /* Không có ưu đãi thì bán giá niêm yết. */
    }
    try {
      final data = await client.get('/web/schools');
      if (mounted) {
        setState(
          () => schools = [
            for (final s in rowsOf(data, 'schools'))
              if (s['active'] == 1) s,
          ],
        );
      }
    } catch (_) {
      /* Không xem được danh bạ trường thì chỉ bán lẻ. */
    }
    try {
      final data = await client.get('/web/combos');
      if (mounted) {
        setState(
          () => comboRules = [
            for (final r in rowsOf(data))
              if (r['active'] == 1) r,
          ],
        );
      }
    } catch (_) {
      /* Không xem được combo thì không hiện nút thêm combo. */
    }
    try {
      final data = await client.get('/web/bank');
      if (mounted && data['configured'] == true) {
        final account = BankAccount.fromJson({
          'bank_name': data['bank_name'],
          'account_number': data['account_number'],
          'account_holder': data['account_holder'],
          'qr_png': data['qr_png'] ?? '',
        });
        setState(() => bankAccount = account);
      }
    } catch (_) {
      /* Chưa cấu hình hoặc không có quyền xem: bán chuyển khoản không hiện QR. */
    }
  }

  Future<void> addCombo() async {
    final choice = await showDialog<ComboChoice>(
      context: context,
      builder: (_) => ComboPickDialog(client: client, combos: comboRules),
    );
    if (choice == null || !mounted) return;
    setState(() {
      error = '';
      for (var i = 0; i < choice.picks.length; i++) {
        final row = choice.picks[i];
        final at = cart.indexWhere((l) => l.variantId == '${row['id']}');
        if (at >= 0) {
          cart[at].quantity += choice.need(i);
        } else {
          cart.add(_CartLine(row, choice.need(i)));
        }
      }
      comboGroups.add(choice);
      cartChanged();
    });
  }

  void removeCombo(ComboChoice group) => setState(() {
    comboGroups.remove(group);
    for (var i = 0; i < group.picks.length; i++) {
      final at = cart.indexWhere(
        (l) => l.variantId == '${group.picks[i]['id']}',
      );
      if (at < 0) continue;
      cart[at].quantity -= group.need(i);
      if (cart[at].quantity <= 0) cart.removeAt(at);
    }
    cartChanged();
  });

  /// Giỏ bị bớt hàng thì bỏ nhóm combo không còn đủ món (giá về giá lẻ).
  void pruneCombos() {
    final left = <String, int>{for (final l in cart) l.variantId: l.quantity};
    final dropped = <ComboChoice>[];
    for (final g in comboGroups) {
      final ok = [
        for (var i = 0; i < g.picks.length; i++)
          (left['${g.picks[i]['id']}'] ?? 0) >= g.need(i),
      ].every((v) => v);
      if (!ok) {
        dropped.add(g);
        continue;
      }
      for (var i = 0; i < g.picks.length; i++) {
        left.update('${g.picks[i]['id']}', (n) => n - g.need(i));
      }
    }
    if (dropped.isNotEmpty) {
      comboGroups.removeWhere(dropped.contains);
      error =
          'Giỏ không còn đủ món nên đã bỏ combo ${dropped.map((g) => g.rule['name']).join(', ')}.';
    }
  }

  bool get schoolSale => saleMode != 'retail';
  bool get schoolReady =>
      saleMode == 'student' ? student != null : schoolId != null;
  String? get activeSchoolId =>
      saleMode == 'student' ? '${student?['school_id']}' : schoolId;

  /// Bảng giá/khuyến mãi dành riêng cho một trường chỉ hiện khi đã chọn đúng trường.
  bool ruleVisible(Map<String, Object?> r) =>
      r['school_only'] != true ||
      (schoolSale && r['school_id'] == activeSchoolId);

  void setSaleMode(String mode) => setState(() {
    saleMode = mode;
    student = null;
    schoolId = null;
    priceListId = null;
    promotionId = null;
    cartChanged();
  });

  Future<void> pickStudent() async {
    final picked = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _StudentPicker(client: client),
    );
    if (picked == null || !mounted) return;
    setState(() {
      student = picked;
      priceListId = null;
      promotionId = null;
      cartChanged();
    });
  }

  bool get hasRule =>
      priceListId != null || promotionId != null || comboGroups.isNotEmpty;

  Map<String, Object?> schoolBody() => {
    if (saleMode == 'student' && student != null) 'student_id': student!['id'],
    if (saleMode == 'school' && schoolId != null) 'school_id': schoolId,
  };

  void scheduleQuote() {
    quoteTimer?.cancel();
    quote = null;
    ruleError = '';
    if (!hasRule || cart.isEmpty) return;
    quoteTimer = Timer(const Duration(milliseconds: 400), () async {
      final mine = ++quoteTicket;
      try {
        final data = await client.post('/web/sell/checkout', {
          ...checkoutBody(),
          'quote': true,
        });
        if (mounted && mine == quoteTicket) {
          setState(() {
            quote = Map<String, Object?>.from(data['quote'] as Map);
            syncReceived();
          });
        }
      } catch (e) {
        if (mounted && mine == quoteTicket) {
          setState(() => ruleError = friendlyError(e));
        }
      }
    });
  }

  Map<String, Object?> checkoutBody() => {
    'id': requestId,
    'items': [
      for (final l in cart) {'variant_id': l.variantId, 'quantity': l.quantity},
    ],
    if (schoolSale)
      ...schoolBody()
    else ...{
      if (customer.id != null) 'customer_id': customer.id,
      if (customer.id == null && customer.name.trim().isNotEmpty) ...{
        'customer_name': customer.name.trim(),
        'phone': customer.phone.trim(),
      },
    },
    'manual_discount': discountValue,
    'received': receivedValue,
    'method': method,
    if (comboGroups.isNotEmpty)
      'combos': [for (final g in comboGroups) g.toJson()],
    if (priceListId != null) 'price_list_id': priceListId,
    if (promotionId != null) 'promotion_id': promotionId,
    if (voucher.text.trim().isNotEmpty) 'voucher': voucher.text.trim(),
    if (widget.reservationId != null) 'reservation_id': widget.reservationId,
  };

  int get subtotal => quote != null ? intOf(quote!['subtotal']) : localSubtotal;
  int get localSubtotal => cart.fold(0, (n, l) => n + l.price * l.quantity);
  int get promoDiscount =>
      quote == null ? 0 : intOf(quote!['promotion_discount']);
  int get discountValue => parseVnd(discount.text);
  int get total => quote != null
      ? intOf(quote!['total'])
      : (localSubtotal - discountValue).clamp(0, maxVnd);
  int get receivedValue => parseVnd(received.text);
  int get debt => total > receivedValue ? total - receivedValue : 0;
  int get change => receivedValue > total ? receivedValue - total : 0;

  void syncReceived() {
    if (!receivedTouched) received.text = total == 0 ? '' : '$total';
  }

  /// Giỏ hoặc ưu đãi đổi: tính lại tổng ở máy chủ (khuyến mãi/bảng giá).
  void cartChanged() {
    pruneCombos();
    syncReceived();
    scheduleQuote();
  }

  void add(Map<String, Object?> row) {
    final i = cart.indexWhere((l) => l.variantId == '${row['id']}');
    setState(() {
      error = '';
      if (i >= 0) {
        cart[i].quantity++;
      } else {
        cart.add(_CartLine(row, 1));
      }
      cartChanged();
    });
  }

  void setQuantity(_CartLine line, int value) => setState(() {
    if (value <= 0) {
      cart.remove(line);
    } else {
      line.quantity = value;
    }
    cartChanged();
  });

  Future<void> checkout() async {
    if (cart.isEmpty) {
      setState(() => error = 'Chưa có hàng trong giỏ.');
      return;
    }
    if (schoolSale && !schoolReady) {
      setState(
        () => error = saleMode == 'student'
            ? 'Chọn học sinh trước khi thanh toán.'
            : 'Chọn trường trước khi thanh toán.',
      );
      return;
    }
    if (debt > 0 && customer.isEmpty && !schoolSale) {
      setState(
        () => error =
            'Khách còn nợ ${vnd(debt)}. Chọn hoặc nhập tên khách để ghi công nợ.',
      );
      return;
    }
    if (ruleError.isNotEmpty) {
      setState(() => error = ruleError);
      return;
    }
    if (hasRule && quote == null) {
      setState(() => error = 'Đang tính ưu đãi, thử lại sau giây lát.');
      return;
    }
    if (discountValue + promoDiscount > subtotal) {
      setState(() => error = 'Giảm giá lớn hơn tiền hàng.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await client.post('/web/sell/checkout', checkoutBody());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => OpsDialog(
          title: 'Đã bán xong',
          width: 420,
          actions: [
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final detail = await client.get('/web/invoices', {
                    'id': '${result['document_id']}',
                  });
                  if (context.mounted) await showWebInvoicePdf(context, detail);
                } catch (e) {
                  if (context.mounted) toast(context, friendlyError(e));
                }
              },
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('In hóa đơn'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Bán đơn mới'),
            ),
          ],
          child: Column(
            children: [
              const Icon(
                Icons.check_circle,
                color: AppColors.success,
                size: 48,
              ),
              const SizedBox(height: 8),
              KeyValue('Số hóa đơn', '${result['code']}', bold: true),
              KeyValue('Tổng tiền', vnd(intOf(result['total']))),
              KeyValue('Khách trả', vnd(intOf(result['paid']))),
              if (intOf(result['change']) > 0)
                KeyValue(
                  'Tiền thối lại',
                  vnd(intOf(result['change'])),
                  bold: true,
                ),
              if (intOf(result['debt']) > 0)
                KeyValue(
                  'Khách còn nợ',
                  vnd(intOf(result['debt'])),
                  bold: true,
                ),
            ],
          ),
        ),
      );
      if (!mounted) return;
      setState(() {
        cart.clear();
        comboGroups.clear();
        discount.clear();
        received.clear();
        voucher.clear();
        priceListId = null;
        promotionId = null;
        saleMode = 'retail';
        student = null;
        schoolId = null;
        quote = null;
        ruleError = '';
        receivedTouched = false;
        method = 'cash';
        customer
          ..id = null
          ..name = ''
          ..phone = ''
          ..debt = 0;
        requestId = const Uuid().v7();
        pickerKey = UniqueKey();
      });
      if (widget.reservationId != null) widget.onDelivered?.call();
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Map<String, Object?>> rulesOf(String kind) => [
    for (final r in rules)
      if (r['kind'] == kind) r,
  ];

  List<Widget> _rulesUi() {
    final lists = rulesOf('price_list').where(ruleVisible).toList(),
        promos = rulesOf('promotion').where(ruleVisible).toList();
    if (lists.isEmpty && promos.isEmpty) return const [];
    final promo = promos.where((r) => r['id'] == promotionId).firstOrNull;
    final needsVoucher = promo?['needs_voucher'] == true;
    DropdownButtonFormField<String?> pick(
      String label,
      List<Map<String, Object?>> items,
      String? value,
      void Function(String?) set,
    ) => DropdownButtonFormField<String?>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Không áp dụng'),
        ),
        for (final r in items)
          DropdownMenuItem<String?>(
            value: '${r['id']}',
            child: Text('${r['name']}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: busy
          ? null
          : (v) => setState(() {
              set(v);
              cartChanged();
            }),
    );
    return [
      const SizedBox(height: 12),
      if (lists.isNotEmpty)
        pick('Bảng giá', lists, priceListId, (v) => priceListId = v),
      if (lists.isNotEmpty && promos.isNotEmpty) const SizedBox(height: 12),
      if (promos.isNotEmpty)
        pick('Khuyến mãi', promos, promotionId, (v) {
          promotionId = v;
          voucher.clear();
        }),
      if (needsVoucher) ...[
        const SizedBox(height: 12),
        TextField(
          controller: voucher,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Mã voucher'),
          onChanged: (_) => setState(cartChanged),
        ),
      ],
      if (ruleError.isNotEmpty) ...[
        const SizedBox(height: 8),
        InlineMessage(ruleError, tone: Tone.danger),
      ],
    ];
  }

  Widget cartPanel() => SectionCard(
    title: widget.reservationId == null ? 'Giỏ hàng' : 'Giao hàng đã giữ',
    trailing: cart.isEmpty
        ? null
        : TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    cart.clear();
                    comboGroups.clear();
                    cartChanged();
                  }),
            child: const Text('Xóa hết'),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cart.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'Bấm một sản phẩm trong danh sách để thêm vào giỏ.',
                style: TextStyle(color: AppColors.muted),
              ),
            ),
          ),
        for (final line in cart) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${line.row['name']} · ${line.row['size']}/${line.row['color']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${vnd(line.price)} × ${line.quantity} = ${vnd(line.price * line.quantity)}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      if (line.quantity > line.free)
                        const Text(
                          'Vượt số còn trong quầy',
                          style: TextStyle(
                            color: AppColors.danger,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Bớt 1',
                  onPressed: () => setQuantity(line, line.quantity - 1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${line.quantity}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Thêm 1',
                  onPressed: () => setQuantity(line, line.quantity + 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                IconButton(
                  tooltip: 'Bỏ khỏi giỏ',
                  onPressed: () => setQuantity(line, 0),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        if (comboRules.isNotEmpty && widget.reservationId == null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: busy ? null : addCombo,
              icon: const Icon(Icons.inventory_outlined),
              label: const Text('Thêm combo'),
            ),
          ),
        ],
        for (final g in comboGroups)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.inventory_outlined),
            title: Text('${g.rule['name']} ×${g.quantity}'),
            subtitle: Text(
              'Giá bộ ${vnd(intOf(g.rule['price']))} · ${g.picks.map((p) => '${p['size']}/${p['color']}').join(', ')}',
            ),
            trailing: IconButton(
              tooltip: 'Bỏ combo (giữ hàng trong giỏ lại bớt đi)',
              onPressed: busy ? null : () => removeCombo(g),
              icon: const Icon(Icons.close),
            ),
          ),
        const SizedBox(height: 12),
        if (widget.reservationId == null && schools.isNotEmpty) ...[
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'retail', label: Text('Bán lẻ')),
              ButtonSegment(value: 'student', label: Text('Theo học sinh')),
              ButtonSegment(value: 'school', label: Text('Cả trường')),
            ],
            selected: {saleMode},
            onSelectionChanged: busy ? null : (v) => setSaleMode(v.first),
          ),
          const SizedBox(height: 8),
        ],
        if (saleMode == 'student')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.school_outlined),
            title: Text(
              student == null
                  ? 'Chưa chọn học sinh'
                  : '${student!['name']} · ${student!['class_name']}',
            ),
            subtitle: Text(
              student == null
                  ? 'Phụ huynh là người thanh toán và ghi nợ.'
                  : '${student!['school_name']} · phụ huynh ${student!['parent_name']}',
            ),
            trailing: OutlinedButton(
              onPressed: busy ? null : pickStudent,
              child: Text(student == null ? 'Chọn' : 'Đổi'),
            ),
          )
        else if (saleMode == 'school')
          DropdownButtonFormField<String>(
            initialValue: schoolId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Trường (công nợ ghi vào trường)',
            ),
            items: [
              for (final s in schools)
                DropdownMenuItem(
                  value: '${s['id']}',
                  child: Text('${s['name']}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: busy
                ? null
                : (v) => setState(() {
                    schoolId = v;
                    priceListId = null;
                    promotionId = null;
                    cartChanged();
                  }),
          )
        else
          CustomerPicker(
            client: client,
            choice: customer,
            locked: widget.reservationId != null,
            onChanged: () => setState(() {}),
          ),
        ..._rulesUi(),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MoneyField(
                controller: discount,
                label: 'Giảm giá',
                onChanged: (_) => setState(cartChanged),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Hình thức'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
                  DropdownMenuItem(value: 'bank', child: Text('Chuyển khoản')),
                ],
                onChanged: (v) => setState(() => method = v ?? 'cash'),
              ),
            ),
          ],
        ),
        if (method == 'bank') BankTransferDetails(account: bankAccount),
        const SizedBox(height: 12),
        MoneyField(
          controller: received,
          label: 'Khách đưa',
          onChanged: (_) => setState(() => receivedTouched = true),
        ),
        const SizedBox(height: 12),
        KeyValue('Tiền hàng', vnd(subtotal)),
        if (promoDiscount > 0) KeyValue('Khuyến mãi', '-${vnd(promoDiscount)}'),
        if (discountValue > 0) KeyValue('Giảm giá', '-${vnd(discountValue)}'),
        KeyValue('Phải thu', vnd(total), bold: true),
        if (change > 0) KeyValue('Thối lại', vnd(change)),
        if (debt > 0) KeyValue('Ghi nợ khách', vnd(debt), bold: true),
        if (error.isNotEmpty) ...[
          const SizedBox(height: 8),
          InlineMessage(error, tone: Tone.danger),
        ],
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: busy || cart.isEmpty || ruleError.isNotEmpty
                ? null
                : checkout,
            icon: const Icon(Icons.payments_outlined),
            label: Text(
              busy
                  ? 'Đang xử lý...'
                  : debt > 0
                  ? 'Thanh toán và ghi nợ ${vnd(debt)}'
                  : 'Thanh toán ${vnd(total)}',
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 900;
      final picker = SectionCard(
        title: 'Sản phẩm',
        child: ProductPicker(
          key: pickerKey,
          client: client,
          onPick: add,
          maxHeight: wide ? box.maxHeight - 200 : 260,
        ),
      );
      if (wide) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: SingleChildScrollView(child: picker)),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: SingleChildScrollView(child: cartPanel()),
              ),
            ],
          ),
        );
      }
      return PageBody(
        children: [
          if (widget.reservationId == null) picker,
          const SizedBox(height: 12),
          cartPanel(),
        ],
      );
    },
  );
}

/// Chọn học sinh theo mã, tên, phụ huynh hoặc số điện thoại.
class _StudentPicker extends StatefulWidget {
  const _StudentPicker({required this.client});
  final OpsClient client;
  @override
  State<_StudentPicker> createState() => _StudentPickerState();
}

class _StudentPickerState extends State<_StudentPicker> {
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
      final data = await widget.client.get('/web/schools', {
        'search': search.text.trim(),
      });
      if (mounted) {
        setState(
          () => rows = [
            for (final r in rowsOf(data, 'students'))
              if (r['active'] == 1) r,
          ],
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: 'Chọn học sinh',
    width: 560,
    busy: busy,
    error: error,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Đóng'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SearchBox(
          controller: search,
          hint: 'Mã, tên học sinh, phụ huynh, SĐT (Enter để tìm)',
          onChanged: (_) {},
          onSubmitted: (_) => load(),
        ),
        BusyBar(busy),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: rows.isEmpty && !busy
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Không có học sinh phù hợp.'),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final r in rows)
                      ListTile(
                        dense: true,
                        title: Text('${r['name']} · ${r['student_code']}'),
                        subtitle: Text(
                          '${r['class_name']} · ${r['school_name']} · ${r['parent_name']} ${r['phone']}',
                        ),
                        onTap: () => Navigator.pop(context, r),
                      ),
                  ],
                ),
        ),
      ],
    ),
  );
}
