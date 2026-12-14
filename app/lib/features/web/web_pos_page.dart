import 'dart:async';

import 'package:flutter/services.dart';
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
    this.onSubmitting,
  });
  final CloudApi api;
  final String? reservationId;
  final VoidCallback? onDelivered;
  final ValueChanged<bool>? onSubmitting;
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
  final scanFocus = FocusNode();
  bool showCart = false,
      scanning = false,
      showCustomer = false,
      showRules = false;
  Map<String, Object?>? retryBody;
  String? reservationCode;
  bool get locked => busy || retryBody != null;
  bool get pricing => hasRule && cart.isNotEmpty && quote == null;
  int get units => cart.fold(0, (n, l) => n + l.quantity);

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
    scanFocus.dispose();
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
      if (!mounted) return;
      final doc = Map<String, Object?>.from(data['document'] as Map);
      if (doc['state'] != 'active' || doc['own'] != true) {
        throw StateError(
          'Phiếu giữ hàng không còn hiệu lực hoặc do máy khác lập.',
        );
      }
      reservationCode = doc['code'] as String?;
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
    voucher.clear();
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
      voucher.clear();
      priceListId = null;
      promotionId = null;
      cartChanged();
    });
  }

  bool refreshPrice = false;
  bool get hasRule =>
      refreshPrice ||
      priceListId != null ||
      promotionId != null ||
      comboGroups.isNotEmpty;

  Map<String, Object?> schoolBody() => {
    if (saleMode == 'student' && student != null) 'student_id': student!['id'],
    if (saleMode == 'school' && schoolId != null) 'school_id': schoolId,
  };

  void scheduleQuote() {
    quoteTimer?.cancel();
    final mine = ++quoteTicket;
    quote = null;
    ruleError = '';
    if (!hasRule || cart.isEmpty) return;
    quoteTimer = Timer(const Duration(milliseconds: 400), () async {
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
    error = '';
    pruneCombos();
    scheduleQuote();
    syncReceived();
  }

  void add(Map<String, Object?> row) {
    if (locked) return;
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
    if (busy || scanning) return;
    if (retryBody != null) return submit(retryBody!);
    if (receivedValue > maxVnd ||
        (received.text.isNotEmpty && int.tryParse(received.text) == null)) {
      setState(() => error = 'Số tiền nhận không hợp lệ.');
      return;
    }
    if (discount.text.isNotEmpty &&
        (int.tryParse(discount.text) == null || discountValue > maxVnd)) {
      setState(() => error = 'Giảm giá không hợp lệ.');
      return;
    }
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
      showCustomer = true;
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
    if (debt > 0) {
      final name = switch (saleMode) {
        'student' => student!['parent_name'] ?? student!['name'],
        'school' => schools.firstWhere((s) => s['id'] == schoolId)['name'],
        _ => customer.name,
      };
      final accepted = await confirmAction(
        context,
        title: 'Xác nhận ghi nợ',
        message: '$name · Đã nhận ${vnd(receivedValue)}. Còn nợ ${vnd(debt)}.',
        confirm: 'Thanh toán và ghi nợ',
      );
      if (!mounted || !accepted || busy) return;
    }
    await submit({...checkoutBody(), 'expected_total': total});
  }

  Future<void> submit(Map<String, Object?> body) async {
    FocusScope.of(context).unfocus();
    widget.onSubmitting?.call(true);
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await client.post('/web/sell/checkout', body);
      if (result['document_id'] != body['id'] ||
          result['code'] is! String ||
          result['total'] != body['expected_total']) {
        throw const FormatException('Hóa đơn không khớp.');
      }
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
              Text(
                '${result['code']}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              const Divider(height: 24),
              KeyValue('Tổng tiền', vnd(intOf(result['total']))),
              KeyValue(
                method == 'cash' ? 'Khách đưa' : 'Đã nhận',
                vnd(intOf(body['received'])),
              ),
              if (intOf(result['change']) > 0)
                KeyValue(
                  'Trả lại khách',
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
      setState(resetSale);
      if (widget.reservationId != null) {
        widget.onDelivered?.call();
      } else if (MediaQuery.sizeOf(context).width >= 1100) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) scanFocus.requestFocus();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          final limited =
              e is CloudError &&
              (e.status == 429 ||
                  e.code == 'CLOUD_LIMIT' ||
                  e.code == 'CLOUD_CPU_LIMIT');
          if (limited) {
            retryBody = body;
            error = 'Cloud đạt giới hạn. Chưa xác nhận được hóa đơn. Giữ tab này và thử lại cùng đơn sau.';
          } else if (e is CloudError &&
              e.status >= 400 &&
              e.status < 500 &&
              e.status != 408 &&
              e.code != 'CHECKOUT_CONFLICT' &&
              e.code != 'INVALID_RESPONSE') {
            retryBody = null;
            error = friendlyError(e);
            if (e.code == 'PRICE_CHANGED') {
              pickerKey = UniqueKey();
              refreshPrice = true;
              cartChanged();
              error = 'Giá vừa thay đổi. Kiểm tra tổng mới trước khi thu tiền.';
            }
          } else {
            retryBody = body;
            error = e is CloudError && e.code == 'CHECKOUT_CONFLICT'
                ? 'Mã đơn đã dùng. Đối chiếu trong Hóa đơn trước khi thu tiền.'
                : 'Chưa xác nhận được hóa đơn. Kiểm tra kết nối rồi thử lại cùng đơn.';
          }
        });
      }
    } finally {
      if (mounted) {
        widget.onSubmitting?.call(false);
        setState(() => busy = false);
      }
    }
  }

  void resetSale() {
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
    refreshPrice = false;
    scheduleQuote();
    error = '';
    retryBody = null;
    receivedTouched = showCart = showCustomer = showRules = false;
    method = 'cash';
    customer
      ..id = null
      ..name = ''
      ..phone = ''
      ..debt = 0;
    requestId = const Uuid().v7();
    pickerKey = UniqueKey();
  }

  Future<void> clearSale() async {
    if (await confirmAction(
          context,
          title: 'Xóa giỏ hàng?',
          message: 'Bỏ $units món và thông tin khách của đơn đang nhập.',
          confirm: 'Xóa giỏ',
          danger: true,
        ) &&
        mounted) {
      setState(resetSale);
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
    ];
  }

  Widget cartPanel() => SectionCard(
    padding: const EdgeInsets.all(14),
    title: widget.reservationId == null
        ? 'Giỏ hàng ($units)'
        : 'Giao phiếu ${reservationCode ?? ''}',
    trailing: widget.reservationId != null
        ? TextButton(
            onPressed: locked ? null : widget.onDelivered,
            child: const Text('Quay lại'),
          )
        : cart.isEmpty
        ? null
        : TextButton(
            onPressed: locked || scanning ? null : clearSale,
            child: const Text('Xóa giỏ'),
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
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${line.row['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Size ${line.row['size']} · ${line.row['color']}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    Text(
                      hasRule
                          ? 'Giá niêm yết ${vnd(line.price)} × ${line.quantity}'
                          : '${vnd(line.price)} × ${line.quantity} = ${vnd(line.price * line.quantity)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (line.quantity > line.free)
                      const Text(
                        'Vượt số còn trong quầy',
                        style: TextStyle(color: AppColors.danger),
                      ),
                  ],
                ),
                if (widget.reservationId == null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Bớt 1',
                        onPressed: () => setQuantity(line, line.quantity - 1),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text(
                        '${line.quantity}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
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
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final entry in const {
                'retail': 'Bán lẻ',
                'student': 'Học sinh',
                'school': 'Cả trường',
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: saleMode == entry.key,
                  onSelected: (_) {
                    if (saleMode != entry.key) setSaleMode(entry.key);
                  },
                ),
            ],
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
                    voucher.clear();
                    priceListId = null;
                    promotionId = null;
                    cartChanged();
                  }),
          )
        else if (widget.reservationId != null ||
            showCustomer ||
            !customer.isEmpty ||
            customer.phone.isNotEmpty)
          CustomerPicker(
            key: ValueKey(requestId),
            client: client,
            choice: customer,
            locked: widget.reservationId != null,
            onChanged: () => setState(cartChanged),
          ),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            if (widget.reservationId == null &&
                !schoolSale &&
                !showCustomer &&
                customer.isEmpty &&
                customer.phone.isEmpty)
              TextButton.icon(
                onPressed: () => setState(() => showCustomer = true),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Thêm khách hàng'),
              ),
            if (rules.any(ruleVisible))
              TextButton.icon(
                icon: const Icon(Icons.sell_outlined),
                label: Text(showRules ? 'Thu gọn ưu đãi' : 'Ưu đãi'),
                onPressed: () => setState(() => showRules = !showRules),
              ),
          ],
        ),
        if (showRules)
          ..._rulesUi()
        else
          for (final rule in rules.where(
            (r) => r['id'] == priceListId || r['id'] == promotionId,
          ))
            Text(
              'Đang áp dụng · ${rule['name']}',
              style: const TextStyle(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w600,
              ),
            ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final fields = <Widget>[
              MoneyField(
                controller: discount,
                label: 'Giảm giá',
                onChanged: (_) => setState(cartChanged),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(requestId),
                isExpanded: true,
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Hình thức'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
                  DropdownMenuItem(value: 'bank', child: Text('Chuyển khoản')),
                ],
                onChanged: (v) => setState(() => method = v ?? 'cash'),
              ),
            ];
            return box.maxWidth >= 370
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: fields.first),
                      const SizedBox(width: 10),
                      Expanded(child: fields.last),
                    ],
                  )
                : Column(
                    children: [
                      fields.first,
                      const SizedBox(height: 12),
                      fields.last,
                    ],
                  );
          },
        ),
        if (method == 'bank') BankTransferDetails(account: bankAccount),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MoneyField(
                controller: received,
                label: method == 'cash' ? 'Khách đưa' : 'Đã nhận',
                onChanged: (_) => setState(() {
                  receivedTouched = true;
                  error = '';
                }),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: pricing
                  ? null
                  : () => setState(() {
                      receivedTouched = false;
                      syncReceived();
                      error = '';
                    }),
              child: const Text('Vừa đủ'),
            ),
          ],
        ),
        if (promoDiscount > 0 || discountValue > 0) ...[
          const Divider(height: 24),
          KeyValue('Tiền hàng', vnd(subtotal)),
          if (promoDiscount > 0)
            KeyValue('Khuyến mãi', '-${vnd(promoDiscount)}'),
          if (discountValue > 0) KeyValue('Giảm giá', '-${vnd(discountValue)}'),
        ],
      ],
    ),
  );

  Widget footer(bool picking) {
    final waiting = scanning || pricing;
    final message = ruleError.isNotEmpty ? ruleError : error;
    final label = busy
        ? 'Đang xử lý…'
        : scanning
        ? 'Đang quét…'
        : retryBody != null
        ? 'Thử lại cùng đơn'
        : picking
        ? 'Xem giỏ · $units món${pricing ? '' : ' · ${vnd(total)}'}'
        : pricing
        ? (ruleError.isNotEmpty ? 'Tính lại giá' : 'Đang tính giá…')
        : debt > 0
        ? 'Thanh toán và ghi nợ ${vnd(debt)}'
        : 'Thanh toán ${vnd(total)}';
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!picking && !waiting && cart.isNotEmpty) ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  const Text(
                    'Phải thu',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    vnd(total),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
              if (change > 0)
                KeyValue('Trả lại khách', vnd(change), bold: true),
              if (debt > 0) KeyValue('Còn nợ', vnd(debt), bold: true),
              const SizedBox(height: 8),
            ],
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  message,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
                onPressed: busy || scanning
                    ? null
                    : picking
                    ? () {
                        scanFocus.unfocus();
                        setState(() => showCart = true);
                      }
                    : ruleError.isNotEmpty
                    ? () => setState(scheduleQuote)
                    : cart.isEmpty || pricing
                    ? null
                    : checkout,
                icon: Icon(
                  picking
                      ? Icons.shopping_cart_outlined
                      : Icons.payments_outlined,
                  size: 20,
                ),
                label: Text(label, textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final delivery = widget.reservationId != null;
      final wide = box.maxWidth >= 830 && !delivery;
      final picking = !wide && !showCart && !delivery && !locked;
      final picker = SingleChildScrollView(
        primary: false,
        child: SectionCard(
          title: 'Sản phẩm',
          padding: const EdgeInsets.all(12),
          trailing: wide
              ? const Text(
                  'F2 · Tìm hàng',
                  style: TextStyle(color: AppColors.muted),
                )
              : null,
          child: ProductPicker(
            key: pickerKey,
            client: client,
            focusNode: scanFocus,
            inCart: {for (final line in cart) line.variantId: line.quantity},
            onScanning: (v) => setState(() => scanning = v),
            onPick: add,
            maxHeight: (box.maxHeight - (wide ? 175 : 260)).clamp(
              120.0,
              1400.0,
            ),
          ),
        ),
      );
      final panel = SingleChildScrollView(
        primary: false,
        child: Column(
          children: [
            if (!wide && !delivery)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: locked
                      ? null
                      : () => setState(() => showCart = false),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Thêm sản phẩm'),
                ),
              ),
            cartPanel(),
          ],
        ),
      );
      final bill = Column(
        children: [
          Expanded(
            child: ExcludeFocus(
              excluding: locked,
              child: AbsorbPointer(absorbing: locked, child: panel),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
            child: SingleChildScrollView(
              primary: false,
              reverse: true,
              child: footer(false),
            ),
          ),
        ],
      );
      return CallbackShortcuts(
        bindings: {
          if (!locked && !delivery)
            const SingleActivator(LogicalKeyboardKey.f2): () {
              setState(() => showCart = false);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) scanFocus.requestFocus();
              });
            },
        },
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 1550 : 700),
            child: Padding(
              padding: EdgeInsets.all(box.maxWidth >= 700 ? 16 : 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!delivery)
                    Flexible(
                      flex: wide
                          ? 11
                          : picking
                          ? 1
                          : 0,
                      fit: FlexFit.tight,
                      child: Offstage(
                        offstage: !wide && !picking,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: box.maxWidth),
                          child: Column(
                            children: [
                              Expanded(
                                child: ExcludeFocus(
                                  excluding: locked || (!wide && !picking),
                                  child: AbsorbPointer(
                                    absorbing: locked,
                                    child: picker,
                                  ),
                                ),
                              ),
                              if (picking)
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: box.maxHeight * 0.45,
                                  ),
                                  child: SingleChildScrollView(
                                    primary: false,
                                    child: footer(true),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (wide) const SizedBox(width: 16),
                  if (!picking) Expanded(flex: 10, child: bill),
                ],
              ),
            ),
          ),
        ),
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
