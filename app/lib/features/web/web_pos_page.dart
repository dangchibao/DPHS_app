import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_bank_page.dart' show WebTransferAccount;
import 'web_cart_cache.dart';
import 'web_combos_page.dart';
import 'web_invoice_pdf.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';
import 'web_sizes_page.dart';
import 'web_status.dart';

part 'web_pos_drafts.dart';

/// Bán hàng tại quầy trên Web: chọn hàng, khách, giảm giá, thu tiền, in hóa đơn.
/// Nếu có [reservationId] thì đây là giao hàng đã giữ cho khách.
class WebPosPage extends StatefulWidget {
  const WebPosPage({
    super.key,
    required this.api,
    this.cache,
    this.reservationId,
    this.onDelivered,
    this.onCheckoutState,
  });
  final CloudApi api;
  final WebCartCache? cache;
  final String? reservationId;
  final VoidCallback? onDelivered;
  final void Function({required bool sending, required bool uncertain})?
  onCheckoutState;
  @override
  State<WebPosPage> createState() => _WebPosPageState();
}

class _WebPosPageState extends State<WebPosPage> {
  late final client = OpsClient(widget.api);
  final cart = <_CartLine>[];
  final drafts = <_Draft>[];
  List<_CartLine>? previousLines;
  List<ComboChoice> previousCombos = [];

  void rememberItems() {
    previousLines = [for (final l in cart) _CartLine(l.row, l.quantity)];
    previousCombos = List.of(comboGroups);
  }

  void undoItems() => setState(() {
    cart
      ..clear()
      ..addAll(previousLines!);
    comboGroups
      ..clear()
      ..addAll(previousCombos);
    previousLines = null;
    previousCombos = [];
    cartChanged();
  });
  int draftNumber = 0;
  bool saveFailed = false;
  String cartNotice = '';
  final customer = CustomerChoice();
  final discount = TextEditingController();
  final received = TextEditingController();
  String method = 'cash', error = '';
  bool busy = false, receivedTouched = false;
  String requestId = const Uuid().v7();
  Key pickerKey = UniqueKey();
  final scanFocus = FocusNode();
  bool showCart = false,
      scanning = false,
      showCustomer = false,
      showSchools = false,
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
    if (widget.reservationId != null) {
      loadReservation();
    } else {
      restoreCarts();
    }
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
        ..phone = '${doc['customer_phone']}'
        ..kind = doc['customer_kind'] as String?;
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

  /// Danh mục phụ trợ chưa tải được: quầy vẫn bán nhưng phải biết để thử lại.
  List<String> missing = const [];

  Future<void> loadRules() async {
    final failed = <String>[];
    Future<void> part(
      String label,
      String path,
      void Function(Map<String, Object?> data) apply,
    ) async {
      try {
        final data = await client.get(path);
        if (mounted) setState(() => apply(data));
      } catch (e) {
        // Vai trò không được xem danh mục này thì không có gì để thử lại.
        if (e is! CloudError || e.status != 403) failed.add(label);
      }
    }

    await Future.wait([
      part('ưu đãi', '/web/rules', (data) => rules = rowsOf(data)),
      part(
        'trường học',
        '/web/schools',
        (data) => schools = [
          for (final s in rowsOf(data, 'schools'))
            if (s['active'] == 1) s,
        ],
      ),
      part(
        'combo',
        '/web/combos',
        (data) => comboRules = [
          for (final r in rowsOf(data))
            if (r['active'] == 1) r,
        ],
      ),
    ]);
    if (mounted) setState(() => missing = failed);
  }

  Future<void> addCombo() async {
    final choice = await showDialog<ComboChoice>(
      context: context,
      builder: (_) => ComboPickDialog(client: client, combos: comboRules),
    );
    if (choice == null || !mounted) return;
    setState(() {
      error = '';
      rememberItems();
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
    rememberItems();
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
  bool get schoolReady => saleMode == 'student'
      ? student != null
      : schools.any((s) => s['id'] == schoolId);
  String? get activeSchoolId =>
      saleMode == 'student' ? '${student?['school_id']}' : schoolId;

  /// Loại khách của đơn, `null` khi chưa rõ thì để máy chủ kiểm tra.
  String? get customerKind => switch (saleMode) {
    'student' => 'parent',
    'school' => 'school',
    _ => customer.id == null ? 'parent' : customer.kind,
  };

  /// Bảng giá/khuyến mãi dành riêng cho một trường hoặc một loại khách chỉ hiện
  /// khi đã chọn đúng.
  bool ruleVisible(Map<String, Object?> r) {
    final only = r['customer_kind'], kind = customerKind;
    if (only != null && kind != null && only != kind) return false;
    return r['school_only'] != true ||
        (schoolSale && r['school_id'] == activeSchoolId);
  }

  /// Đổi khách thì bỏ ưu đãi mà khách mới không được dùng.
  void customerChanged() => setState(() {
    final hidden = {
      for (final r in rules)
        if (!ruleVisible(r)) r['id'],
    };
    if (hidden.contains(priceListId)) priceListId = null;
    if (hidden.contains(promotionId)) {
      promotionId = null;
      voucher.clear();
    }
    cartChanged();
  });

  /// Khách đại lý mà chưa chọn bảng giá thì dễ bán nhầm giá lẻ.
  List<Widget> dealerHint() {
    if (schoolSale || customer.kind != 'dealer' || priceListId != null) {
      return const [];
    }
    final lists = [
      for (final r in rulesOf('price_list'))
        if (r['customer_kind'] == 'dealer') r,
    ];
    if (lists.isEmpty) return const [];
    final only = lists.length == 1 ? lists.single : null;
    return [
      InlineMessage(
        'Khách đại lý đang tính theo giá bán lẻ.',
        tone: Tone.warning,
        action: only == null && showRules
            ? null
            : TextButton(
                onPressed: locked || scanning
                    ? null
                    : () => setState(() {
                        if (only == null) {
                          showRules = true;
                        } else {
                          priceListId = '${only['id']}';
                          cartChanged();
                        }
                      }),
                child: Text(
                  only == null ? 'Chọn bảng giá' : 'Dùng ${only['name']}',
                ),
              ),
      ),
    ];
  }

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
            final next = Map<String, Object?>.from(data['quote'] as Map);
            final variants = {
              for (final row in rowsOf(next, 'variants')) row['id']: row,
            };
            for (final line in cart) {
              final current = variants[line.variantId];
              if (current == null) continue;
              if (line.price != intOf(current['price'])) {
                cartNotice =
                    'Giá đã thay đổi. Kiểm tra lại số tiền trước khi thu.';
              }
              line.row.addAll(current);
            }
            quote = next;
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

  /// Ngân hàng không trả lại tiền thừa ngay tại quầy như tiền mặt.
  String get bankError => method == 'bank' && cart.isNotEmpty && change > 0
      ? 'Tiền chuyển khoản vượt tổng hóa đơn ${vnd(change)}. Nhập đúng số phải thu.'
      : '';

  void syncReceived() {
    if (!receivedTouched) received.text = total == 0 ? '' : groupedVnd(total);
  }

  /// Giỏ hoặc ưu đãi đổi: tính lại tổng ở máy chủ (khuyến mãi/bảng giá).
  void cartChanged() {
    error = '';
    pruneCombos();
    scheduleQuote();
    if (cart.isEmpty) receivedTouched = false;
    syncReceived();
    saveCarts();
  }

  void add(Map<String, Object?> row) {
    if (locked) return;
    final i = cart.indexWhere((l) => l.variantId == '${row['id']}');
    final available =
        intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
    if (available <= (i >= 0 ? cart[i].quantity : 0)) {
      setState(
        () => error =
            "${row['name']} · size ${row['size']} không còn đủ hàng tại quầy.",
      );
      return;
    }
    setState(() {
      error = '';
      rememberItems();
      if (i >= 0) {
        cart[i].quantity++;
      } else {
        cart.add(_CartLine(row, 1));
      }
      cartChanged();
    });
  }

  void setQuantity(_CartLine line, int value) => setState(() {
    rememberItems();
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
        (received.text.isNotEmpty &&
            int.tryParse(received.text.replaceAll('.', '')) == null)) {
      setState(() => error = 'Số tiền nhận không hợp lệ.');
      return;
    }
    if (discount.text.isNotEmpty &&
        (int.tryParse(discount.text.replaceAll('.', '')) == null ||
            discountValue > maxVnd)) {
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
    if (!schoolSale && customer.phoneOnly) {
      setState(() => error = CustomerChoice.needsName);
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
    if (bankError.isNotEmpty) {
      setState(() => error = bankError);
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
    widget.onCheckoutState?.call(sending: true, uncertain: true);
    setState(() {
      busy = true;
      error = '';
      // Ghi nguyên bản gửi trước khi gọi mạng, kể cả lần thử đầu tiên.
      saveCarts(pending: body);
    });
    try {
      final result = await client.post('/web/sell/checkout', body);
      if (!WebOperation.sale.confirmed(body, result)) {
        throw const FormatException('Hóa đơn không khớp.');
      }
      if (!mounted) return;
      // F5 ở màn in cũng không được mở lại giỏ vừa thu tiền.
      saveCarts(omitCurrent: true);
      widget.onCheckoutState?.call(sending: true, uncertain: false);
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
                  if (context.mounted) {
                    await showWebInvoicePdf(context, client, detail);
                  }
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
              DocumentIdentity(DocumentRef(result['code']), showTitle: true),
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
              e.code != 'IDEMPOTENCY_CONFLICT' &&
              e.code != 'INVALID_RESPONSE') {
            retryBody = null;
            saveCarts();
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
                : 'Chưa xác nhận được hóa đơn. Đừng thu tiền lần nữa. Khi có mạng, thử lại cùng đơn.';
          }
        });
      }
    } finally {
      if (mounted) {
        widget.onCheckoutState?.call(
          sending: false,
          uncertain: retryBody != null,
        );
        setState(() => busy = false);
      }
    }
  }

  void resetSale() {
    cartNotice = '';
    previousLines = null;
    previousCombos = [];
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
    receivedTouched = showCart = showCustomer = showRules = showSchools = false;
    method = 'cash';
    customer
      ..id = null
      ..name = ''
      ..phone = ''
      ..debt = 0
      ..kind = null;
    requestId = const Uuid().v7();
    pickerKey = UniqueKey();
  }

  bool get hasCurrent =>
      cart.isNotEmpty ||
      !customer.isEmpty ||
      customer.phone.isNotEmpty ||
      schoolSale ||
      discount.text.isNotEmpty ||
      receivedTouched ||
      priceListId != null ||
      promotionId != null ||
      voucher.text.isNotEmpty;

  _Draft snapshot([String label = '']) => (
    id: requestId,
    label: label,
    lines: List.of(cart),
    combos: List.of(comboGroups),
    customer: CustomerChoice(
      id: customer.id,
      name: customer.name,
      phone: customer.phone,
      debt: customer.debt,
      kind: customer.kind,
    ),
    mode: saleMode,
    student: student,
    school: schoolId,
    priceList: priceListId,
    promotion: promotionId,
    voucher: voucher.text,
    discount: discount.text,
    method: method,
    received: received.text,
    touched: receivedTouched,
  );

  void saveCarts({bool omitCurrent = false, Map<String, Object?>? pending}) {
    final cache = widget.cache;
    if (cache == null || widget.reservationId != null) return;
    final include = !omitCurrent && hasCurrent;
    saveFailed = !cache.save(
      !include && drafts.isEmpty
          ? null
          : {
              'number': draftNumber,
              'drafts': [for (final draft in drafts) _encodeDraft(draft)],
              if (include) 'current': _encodeDraft(snapshot()),
              if (include && pending != null) ...{
                'pending': pending,
                'quote': quote,
              },
            },
    );
  }

  void loadDraft(_Draft target) {
    requestId = target.id;
    cart.addAll(target.lines);
    comboGroups.addAll(target.combos);
    customer
      ..id = target.customer.id
      ..name = target.customer.name
      ..phone = target.customer.phone
      ..debt = target.customer.debt
      ..kind = target.customer.kind;
    saleMode = target.mode;
    student = target.student;
    schoolId = target.school;
    priceListId = target.priceList;
    promotionId = target.promotion;
    voucher.text = target.voucher;
    discount.text = target.discount;
    method = target.method;
    received.text = target.received;
    receivedTouched = target.touched;
    showCart = true;
    refreshPrice = true;
  }

  void restoreCarts() {
    final cache = widget.cache;
    if (cache == null) return;
    try {
      if (cache.restoreFailed) throw const FormatException();
      final data = cache.takeInitial();
      if (data == null) return;
      draftNumber = data['number'] as int;
      var partial = data['incomplete'] == true;
      for (final raw in data['drafts'] as List? ?? const []) {
        try {
          drafts.add(_decodeDraft(raw as Map<String, Object?>));
        } catch (_) {
          partial = true;
        }
      }
      final current = data['current'] as Map<String, Object?>?;
      final pending = data['pending'] as Map<String, Object?>?;
      if (partial) {
        cartNotice =
            'Chỉ khôi phục được một phần. Còn ${drafts.length} giỏ tạm. Kiểm tra Hóa đơn trước khi thu tiền.';
      }
      if (current != null) loadDraft(_decodeDraft(current));
      if (pending != null) {
        if (pending['id'] != requestId || cart.isEmpty) {
          throw const FormatException();
        }
        retryBody = pending;
        quote = data['quote'] as Map<String, Object?>?;
        refreshPrice = false;
        error = 'Hóa đơn chưa xác nhận. Đừng thu tiền lần nữa. Kiểm tra Hóa đơn hoặc thử lại cùng đơn.';
        widget.onCheckoutState?.call(sending: false, uncertain: true);
        return;
      }
      if (current != null) {
        // Báo giá có kiểm tra tồn. Không tự gửi thanh toán khi khôi phục.
        scheduleQuote();
        syncReceived();
      }
      if (partial) return;
      cartNotice = current == null
          ? 'Đã khôi phục ${drafts.length} giỏ tạm.'
          : 'Đã khôi phục giỏ. Kiểm tra lại số lượng và tiền trước khi thu.';
    } catch (_) {
      resetSale();
      saveCarts();
      cartNotice =
          'Không mở được giỏ cũ. Nếu vừa thu tiền, hãy đối chiếu Hóa đơn.';
    }
  }

  void switchCart([_Draft? target]) {
    if (locked || scanning || widget.reservationId != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (hasCurrent) {
        final name = switch (saleMode) {
          'student' => student?['name'],
          'school' =>
            schools.where((s) => s['id'] == schoolId).firstOrNull?['name'],
          _ => customer.name,
        };
        final label = name == null || '$name'.trim().isEmpty
            ? 'Khách lẻ'
            : '$name';
        drafts.add(snapshot('Giỏ ${++draftNumber} · $label · $units món'));
      }
      resetSale();
      if (target == null) {
        saveCarts();
      } else {
        drafts.remove(target);
        loadDraft(target);
        cartChanged();
      }
    });
  }

  bool get otherCounters => widget.cache?.hasOthers == true;
  bool get hasMenu => drafts.isNotEmpty || otherCounters;

  Future<void> openCounter(SavedCounter counter) async {
    final cache = widget.cache;
    if (cache == null || locked || scanning) return;
    if (saveFailed) {
      setState(() => error = 'Hãy xử lý giỏ chưa lưu trước khi đổi quầy.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => busy = true);
    try {
      final opened = await cache.selectCounter(counter.slot);
      if (!mounted) return;
      if (!opened) {
        setState(
          () => error = 'Giỏ này đang mở ở tab khác hoặc đã xử lý xong.',
        );
        return;
      }
      setState(() {
        resetSale();
        drafts.clear();
        restoreCarts();
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Chưa mở được quầy đã lưu. Giỏ hiện tại vẫn còn.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String counterTitle(SavedCounter counter) {
    final time = DateTime.fromMillisecondsSinceEpoch(counter.saved);
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${two(time.hour)}:${two(time.minute)} · ${two(time.day)}/${two(time.month)}';
    return '${counter.pending ? "Chờ xác nhận" : "Quầy đã lưu"} · $stamp';
  }

  Widget draftMenu() => PopupMenuButton<Object>(
    enabled: !locked && !scanning,
    tooltip: 'Mở giỏ tạm',
    onSelected: (choice) {
      if (choice is _Draft) switchCart(choice);
      if (choice is SavedCounter) unawaited(openCounter(choice));
    },
    itemBuilder: (_) => [
      const PopupMenuItem(
        enabled: false,
        child: Text('Chọn giỏ để tiếp tục. Giỏ hiện tại sẽ được cất tạm.'),
      ),
      for (final d in drafts) PopupMenuItem(value: d, child: Text(d.label)),
      if (otherCounters) ...[
        const PopupMenuDivider(),
        const PopupMenuItem(
          enabled: false,
          child: Text('Quầy khác trên trình duyệt này'),
        ),
        for (final other in widget.cache!.otherCounters())
          PopupMenuItem(
            value: other,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  counterTitle(other),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text('${other.units} món · ${other.drafts} giỏ tạm'),
              ],
            ),
          ),
      ],
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Text(
        drafts.isEmpty ? 'Giỏ đã lưu' : 'Giỏ tạm (${drafts.length})',
        style: const TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Future<void> clearSale() async {
    if (await confirmAction(
          context,
          title: 'Xóa giỏ hàng?',
          message: 'Bỏ $units món và thông tin khách của đơn đang nhập.',
          confirm: 'Xóa giỏ',
          danger: true,
        ) &&
        mounted) {
      setState(() {
        resetSale();
        saveCarts();
      });
    }
  }

  List<Map<String, Object?>> rulesOf(String kind) => [
    for (final r in rules)
      if (r['kind'] == kind) r,
  ];

  List<Widget> _rulesUi() {
    final lists = rulesOf('price_list').where(ruleVisible).toList(),
        promos = rulesOf('promotion').where(ruleVisible).toList();
    if (lists.isEmpty &&
        promos.isEmpty &&
        priceListId == null &&
        promotionId == null) {
      return const [];
    }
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
        if (value != null && !items.any((r) => r['id'] == value))
          DropdownMenuItem<String?>(
            value: value,
            enabled: false,
            child: const Text('Chưa tải được ưu đãi'),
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
      if (lists.isNotEmpty || priceListId != null)
        pick('Bảng giá', lists, priceListId, (v) => priceListId = v),
      if (lists.isNotEmpty && promos.isNotEmpty) const SizedBox(height: 12),
      if (promos.isNotEmpty || promotionId != null)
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

  List<int> cashChoices() {
    final values = <int>{
      for (final step in [10000, 50000, 100000, 200000, 500000])
        (total ~/ step + 1) * step,
    }.where((n) => n <= maxVnd).toList()..sort();
    return values;
  }

  Future<void> purchaseHistory() async {
    final id = customer.id;
    if (id == null || scanning || locked) return;
    final lines = await showDialog<List<Map<String, Object?>>>(
      context: context,
      builder: (_) => _PurchaseHistory(
        client: client,
        id: id,
        name: customer.name,
        canCopy: cart.isEmpty,
      ),
    );
    if (!mounted ||
        lines == null ||
        lines.isEmpty ||
        locked ||
        customer.id != id ||
        cart.isNotEmpty) {
      return;
    }
    setState(() {
      rememberItems();
      cart.addAll([for (final r in lines) _CartLine(r, intOf(r['quantity']))]);
      refreshPrice = true;
      cartChanged();
    });
  }

  Future<void> suggestSize() => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 680),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: CloseButton(onPressed: () => Navigator.pop(context)),
            ),
            Expanded(child: WebSizesPage(api: widget.api, canEdit: false)),
          ],
        ),
      ),
    ),
  );

  Widget cartPanel() => SectionCard(
    padding: const EdgeInsets.all(14),
    title: widget.reservationId == null
        ? 'Giỏ hàng ($units)'
        : 'Giao phiếu ${DocumentRef(reservationCode).number}',
    trailing: widget.reservationId != null
        ? TextButton(
            onPressed: locked ? null : widget.onDelivered,
            child: const Text('Quay lại'),
          )
        : !hasCurrent
        ? null
        : TextButton(
            onPressed: locked || scanning ? null : clearSale,
            child: const Text('Xóa giỏ'),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.reservationId == null &&
            (cart.isNotEmpty || hasMenu || previousLines != null))
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (cart.isNotEmpty)
                TextButton.icon(
                  onPressed: locked || scanning ? null : () => switchCart(),
                  icon: const Icon(Icons.pause_circle_outline),
                  label: const Text('Cất giỏ'),
                ),
              if (previousLines != null)
                IconButton(
                  tooltip: 'Hoàn tác thay đổi hàng',
                  icon: const Icon(Icons.undo),
                  onPressed: locked || scanning ? null : undoItems,
                ),
              if (hasMenu) draftMenu(),
            ],
          ),
        if (cartNotice.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InlineMessage(
              cartNotice,
              onClose: () => setState(() => cartNotice = ''),
            ),
          ),
        if (missing.isNotEmpty)
          InlineMessage(
            'Chưa tải được ${missing.join(', ')}. Vẫn bán được theo giá niêm yết.',
            tone: Tone.warning,
            action: TextButton(
              onPressed: loadRules,
              child: const Text('Tải lại'),
            ),
          ),
        if (widget.cache != null &&
            !saveFailed &&
            (hasCurrent || drafts.isNotEmpty))
          Text(
            widget.cache!.persistent
                ? 'Đã lưu trên trình duyệt này · Giỏ tạm không giữ hàng.'
                : 'Chỉ lưu đến khi đóng tab. Hãy hoàn tất giỏ trước khi đóng.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        if (cart.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'Bấm vào size để thêm sản phẩm vào giỏ.',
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
                      QuantityStepper(
                        name:
                            '${line.row['name']} · Size ${line.row['size']} · ${line.row['color']}',
                        value: line.quantity,
                        min: 0,
                        max: line.free,
                        onChanged: (v) => setQuantity(line, v),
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
        if (widget.reservationId == null &&
            (schools.isNotEmpty || schoolSale) &&
            (showSchools || schoolSale)) ...[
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
            key: ValueKey('school-$requestId-$schoolId'),
            initialValue: schoolId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Trường (công nợ ghi vào trường)',
            ),
            items: [
              if (schoolId != null && !schools.any((s) => s['id'] == schoolId))
                DropdownMenuItem(
                  value: schoolId,
                  enabled: false,
                  child: const Text('Chưa tải được trường đã chọn'),
                ),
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
            onChanged: customerChanged,
          ),
        ...dealerHint(),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            if (widget.reservationId == null &&
                !schoolSale &&
                customer.id != null)
              TextButton.icon(
                icon: const Icon(Icons.history),
                label: const Text('Lịch sử mua'),
                onPressed: scanning ? null : purchaseHistory,
              ),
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
            if (widget.reservationId == null &&
                schools.isNotEmpty &&
                !schoolSale)
              TextButton.icon(
                icon: const Icon(Icons.school_outlined),
                label: Text(showSchools ? 'Ẩn trường học' : 'Bán theo trường'),
                onPressed: () => setState(() => showSchools = !showSchools),
              ),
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
        if (showRules) ...[
          MoneyField(
            controller: discount,
            label: 'Giảm giá',
            onChanged: (_) => setState(cartChanged),
          ),
          const SizedBox(height: 12),
        ],
        DropdownButtonFormField<String>(
          key: ValueKey('method-$requestId'),
          isExpanded: true,
          initialValue: method,
          decoration: const InputDecoration(labelText: 'Hình thức'),
          items: const [
            DropdownMenuItem(value: 'cash', child: Text('Tiền mặt')),
            DropdownMenuItem(value: 'bank', child: Text('Chuyển khoản')),
          ],
          onChanged: (v) => setState(() {
            method = v ?? 'cash';
            receivedTouched = false;
            syncReceived();
            saveCarts();
            error = '';
          }),
        ),
        if (method == 'bank')
          WebTransferAccount(key: ValueKey('bank-$requestId'), client: client),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MoneyField(
                controller: received,
                enabled: cart.isNotEmpty,
                label: method == 'cash' ? 'Khách đưa' : 'Đã nhận',
                onChanged: (_) => setState(() {
                  receivedTouched = true;
                  saveCarts();
                  error = '';
                }),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: pricing || cart.isEmpty
                  ? null
                  : () => setState(() {
                      receivedTouched = false;
                      syncReceived();
                      saveCarts();
                      error = '';
                    }),
              child: const Text('Vừa đủ'),
            ),
          ],
        ),
        if (bankError.isNotEmpty && !pricing) ...[
          const SizedBox(height: 8),
          InlineMessage(bankError, tone: Tone.warning),
        ],
        if (method == 'cash' && cart.isNotEmpty && !pricing && total > 0) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final cash in cashChoices())
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(72, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => setState(() {
                    receivedTouched = true;
                    received.text = groupedVnd(cash);
                    saveCarts();
                    error = '';
                  }),
                  child: Text(groupedVnd(cash)),
                ),
            ],
          ),
        ],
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
              if (method == 'cash')
                KeyValue('Trả lại khách', vnd(change), bold: true),
              if (debt > 0) KeyValue('Còn nợ', vnd(debt), bold: true),
              const SizedBox(height: 8),
            ],
            if (saveFailed)
              InlineMessage(
                'Không lưu được giỏ đầy đủ. Đừng đóng hoặc tải lại trang. Kiểm tra dung lượng trình duyệt.',
                tone: Tone.warning,
                action: TextButton(
                  onPressed: busy || scanning
                      ? null
                      : () {
                          setState(() => saveCarts(pending: retryBody));
                        },
                  child: const Text('Thử lưu giỏ'),
                ),
              ),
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
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (wide)
                const Text(
                  'F2 · Tìm hàng',
                  style: TextStyle(color: AppColors.muted),
                ),
              if (picking && hasMenu) draftMenu(),
              if (wide || !hasMenu)
                TextButton.icon(
                  icon: const Icon(Icons.straighten),
                  label: const Text('Gợi ý size'),
                  onPressed: locked || scanning ? null : suggestSize,
                )
              else
                IconButton(
                  tooltip: 'Gợi ý size',
                  icon: const Icon(Icons.straighten),
                  onPressed: scanning ? null : suggestSize,
                ),
            ],
          ),
          child: ProductPicker(
            key: pickerKey,
            mode: SizePickMode.count,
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
      return WebWorkGuard(
        active:
            locked ||
            scanning ||
            ((widget.cache == null || saveFailed || delivery) &&
                (drafts.isNotEmpty || hasCurrent)),
        child: CallbackShortcuts(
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
        ),
      );
    },
  );
}

/// Tra các trang hóa đơn của khách để chọn đơn mua lại.
class _PurchaseHistory extends StatefulWidget {
  const _PurchaseHistory({
    required this.client,
    required this.id,
    required this.name,
    required this.canCopy,
  });
  final OpsClient client;
  final String id, name;
  final bool canCopy;
  @override
  State<_PurchaseHistory> createState() => _PurchaseHistoryState();
}

class _PurchaseHistoryState extends State<_PurchaseHistory> {
  List<Map<String, Object?>> docs = [];
  int page = 1, target = 1;
  bool more = false;
  String error = '';
  bool busy = false, failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([String? reorder, int wanted = 1]) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
      error = '';
      if (reorder == null) target = wanted;
    });
    try {
      final data = await widget.client.get('/web/invoices', {
        'customer_id': widget.id,
        'reorder_id': ?reorder,
        if (reorder == null && target > 1) 'page': '$target',
      });
      if (!mounted) return;
      final rows = rowsOf(data);
      if (reorder == null) {
        docs = rows;
        page = target;
        more = data['has_more'] == true;
      } else {
        final missing = rows
            .where(
              (r) =>
                  intOf(r['quantity']) >
                  intOf(r['device_quantity']) - intOf(r['reserved_quantity']),
            )
            .firstOrNull;
        if (missing != null) {
          error =
              "${missing['name']} size ${missing['size']} không đủ hàng. Giỏ chưa thay đổi.";
        } else {
          Navigator.pop(context, rows);
        }
      }
    } catch (e) {
      error = friendlyError(e);
      failed = reorder == null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: 'Lịch sử mua · ${widget.name}',
    busy: busy,
    error: error,
    actions: [
      if (failed)
        FilledButton(
          onPressed: busy ? null : () => load(null, target),
          child: const Text('Thử lại'),
        ),
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Đóng'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.canCopy
              ? 'Mua lại chỉ thêm hàng vào giỏ theo giá hiện tại. Ưu đãi và thanh toán cũ không được sao chép.'
              : 'Cất giỏ hiện tại trước nếu muốn mua lại một đơn.',
        ),
        if (docs.isEmpty && !busy && error.isEmpty)
          const Text('Chưa có hóa đơn.'),
        ResultPager(
          page: page,
          more: more,
          busy: busy,
          onPage: (p) => load(null, p),
        ),
        for (final d in docs)
          OperationRow(
            title: Text(DocumentRef(d['code']).title),
            subtitle: Text(
              "${dayText(d['issued_at'])} · ${vnd(intOf(d['total']))}",
            ),
            trailing: d['cancelled'] == 1
                ? const Text('Đã hủy')
                : d['type'] == 'HD'
                ? OutlinedButton(
                    onPressed: busy || !widget.canCopy
                        ? null
                        : () => load("${d['id']}"),
                    child: const Text('Mua lại'),
                  )
                : const Text('Đổi trả'),
          ),
      ],
    ),
  );
}

class _StudentPicker extends StatefulWidget {
  const _StudentPicker({required this.client});
  final OpsClient client;
  @override
  State<_StudentPicker> createState() => _StudentPickerState();
}

class _StudentPickerState extends State<_StudentPicker>
    with WebResultList<_StudentPicker> {
  @override
  OpsClient get client => widget.client;
  @override
  String get endpoint => '/web/schools';
  @override
  Map<String, String> get filters => {'active': '1'};
  @override
  void acceptRows(Map<String, Object?> data) {
    rows = [
      for (final row in rowsOf(data, 'students'))
        if (row['active'] == 1) row,
    ];
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: 'Chọn học sinh',
    width: 560,
    busy: busy,
    error: error,
    actions: [
      if (error.isNotEmpty)
        FilledButton(onPressed: refreshPage, child: const Text('Thử lại')),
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
          hint: 'Mã, tên học sinh, phụ huynh, SĐT',
          onChanged: searchChanged,
          onSubmitted: (_) => load(),
        ),
        pager,
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: rows.isEmpty && !busy
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Không có học sinh phù hợp.'),
                )
              : ListView(
                  shrinkWrap: true,
                  primary: false,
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
