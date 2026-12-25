part of 'web_pos_page.dart';

class _CartLine {
  _CartLine(Map<String, Object?> row, this.quantity) : row = Map.of(row);
  final Map<String, Object?> row;
  int quantity;
  String get variantId => '${row['id']}';
  int get price => intOf(row['price']);
  int get free =>
      intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
}

// Giỏ tạm không đặt giữ tồn, không phải chứng từ hay hàng đợi đồng bộ.
typedef _Draft = ({
  String id,
  String label,
  List<_CartLine> lines,
  List<ComboChoice> combos,
  CustomerChoice customer,
  String mode,
  Map<String, Object?>? student,
  String? school,
  String? priceList,
  String? promotion,
  String voucher,
  String discount,
  String method,
  String received,
  bool touched,
});

// Chỉ giữ các trường hiển thị và dữ liệu nhập cần thiết. Không sao chép
// phản hồi API nguyên khối, thông tin tài khoản ngân hàng hay phiên đăng nhập.
Map<String, Object?> _encodeDraft(_Draft draft) {
  Map<String, Object?> fields(Map<String, Object?> source, List<String> keys) =>
      {for (final key in keys) key: source[key]};
  return {
    'id': draft.id,
    'label': draft.label,
    'lines': [
      for (final line in draft.lines)
        {
          'quantity': line.quantity,
          'row': fields(line.row, const [
            'id',
            'name',
            'color',
            'size',
            'price',
            'device_quantity',
            'reserved_quantity',
          ]),
        },
    ],
    'combos': [
      for (final group in draft.combos)
        {
          ...group.toJson(),
          'name': group.rule['name'],
          'price': group.rule['price'],
          'parts': [
            for (final p in group.parts) {'quantity': p['quantity']},
          ],
        },
    ],
    'customer': {
      'id': draft.customer.id,
      'name': draft.customer.name,
      'phone': draft.customer.phone,
      'debt': draft.customer.debt,
      'kind': draft.customer.kind,
    },
    'mode': draft.mode,
    if (draft.student != null)
      'student': fields(draft.student!, const [
        'id',
        'name',
        'class_name',
        'school_id',
        'school_name',
        'parent_name',
      ]),
    'school': draft.school,
    'priceList': draft.priceList,
    'promotion': draft.promotion,
    'voucher': draft.voucher,
    'discount': draft.discount,
    'method': draft.method,
    'received': draft.received,
    'touched': draft.touched,
  };
}

_Draft _decodeDraft(Map<String, Object?> data) {
  final customer = data['customer'] as Map<String, Object?>;
  final lines = [
    for (final line in rowsOf(data, 'lines'))
      _CartLine(line['row'] as Map<String, Object?>, line['quantity'] as int),
  ];
  final byId = {for (final l in lines) l.variantId: l.row};
  final combos = [
    for (final group in rowsOf(data, 'combos'))
      ComboChoice(
        {
          'id': group['rule_id'],
          'name': group['name'],
          'price': group['price'],
          'parts': group['parts'],
        },
        [for (final id in group['picks'] as List) byId[id]!],
        group['quantity'] as int,
      ),
  ];
  return (
    id: data['id'] as String,
    label: data['label'] as String,
    customer: CustomerChoice(
      id: customer['id'] as String?,
      name: customer['name'] as String,
      phone: customer['phone'] as String,
      debt: customer['debt'] as int,
      kind: customer['kind'] as String?,
    ),
    lines: lines,
    combos: combos,
    mode: data['mode'] as String,
    school: data['school'] as String?,
    student: data['student'] as Map<String, Object?>?,
    priceList: data['priceList'] as String?,
    promotion: data['promotion'] as String?,
    voucher: data['voucher'] as String,
    discount: data['discount'] as String,
    method: data['method'] as String,
    received: data['received'] as String,
    touched: data['touched'] as bool,
  );
}
