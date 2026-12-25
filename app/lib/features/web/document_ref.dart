import 'dart:convert';

/// Chỉ phục vụ hiển thị. Mọi thao tác ghi tiếp tục dùng UUID của chứng từ.
class DocumentRef {
  static const labels = {
    'HD': 'Hóa đơn',
    'DT': 'Phiếu đổi trả',
    'DH': 'Phiếu giữ hàng',
    'MR': 'Đơn may',
    'CK': 'Chuyển kho',
  };
  static final _pattern = RegExp(
    r'^(HD|DT|DH|MR|CK)-([A-Za-z0-9_]+)-([A-Za-z0-9_]+)-(\d{4})(\d{2})(\d{2})-(\d{3,})$',
  );

  factory DocumentRef(Object? value) {
    final code = value?.toString() ?? '';
    final m = _pattern.firstMatch(code);
    if (m != null) {
      final date = '${m[4]}-${m[5]}-${m[6]}';
      final parsed = DateTime.tryParse('${date}T00:00:00Z');
      if (parsed != null && parsed.toIso8601String().startsWith(date)) {
        return DocumentRef._(
          code,
          m[1]!,
          m[7]!,
          '${m[6]}/${m[5]}/${m[4]}',
          '${m[2]} · Quầy ${m[3] == 'WEB' ? 'Web' : m[3]}',
        );
      }
    }
    return DocumentRef._(code, '', '', '', '');
  }
  const DocumentRef._(
    this.code,
    this.type,
    this.serial,
    this.date,
    this.location,
  );
  final String code, type, serial, date, location;
  bool get recognized => type.isNotEmpty;
  String get number => recognized ? '#$serial' : code;
  String get title => recognized ? '${labels[type]} $number' : code;
  String get context => recognized ? '$date · $location' : '';
  String get summary => recognized ? '$title · $context' : code;

  static final _numberQuery = RegExp(
    r'^(?:(HD|DT|MR|DH|CK)\s*-?\s*)?#?\s*(\d{1,9})$',
    caseSensitive: false,
  );

  static bool isNumberQuery(String input) {
    final m = _numberQuery.firstMatch(input);
    return m != null &&
        (m[1] != null || input.startsWith('#') || input.length <= 3);
  }

  bool matchesNumber(String input) {
    final m = _numberQuery.firstMatch(input);
    return recognized &&
        m != null &&
        (m[1] == null || m[1]!.toUpperCase() == type) &&
        int.parse(m[2]!) == int.tryParse(serial);
  }
}

Map<String, dynamic> documentMetadata(Map<String, Object?> doc) {
  try {
    final decoded = jsonDecode('${doc['metadata_json'] ?? '{}'}');
    if (decoded is Map<String, dynamic>) return decoded;
  } on FormatException {
    // Các chứng từ cũ có thể thiếu thông tin bổ sung.
  }
  return {};
}

/// Loại phiếu DT trong danh sách hóa đơn và lịch sử đổi trả.
String returnKindLabel(Map<String, Object?> row) => switch (row) {
  {'void_original': 1, 'original_type': 'MR'} => 'Hủy đơn may',
  {'void_original': 1} => 'Hủy hóa đơn',
  {'kind': 'exchange'} => 'Đổi hàng',
  _ => 'Trả hàng',
};

/// Các dòng tiền của phiếu hủy đơn may, `null` nếu là loại phiếu khác. Phiếu này
/// không nhận hàng về nên không in "giá trị hàng trả".
List<(String, int)>? tailorCancelAmounts(Map<String, dynamic> meta) {
  final kept = meta['deposit_kept'];
  if (kept is! int) return null;
  int of(String key) => switch (meta[key]) {
    final int n => n,
    _ => 0,
  };
  final paid = kept + of('refund'), debt = of('debt_offset');
  return [
    ('Giá trị đơn may', paid + debt),
    ('Khách đã trả', paid),
    if (debt > 0) ('Nợ đã xóa', debt),
    ('Cửa hàng giữ lại', kept),
  ];
}

String settlementLabel(Map<String, dynamic> meta) {
  if (meta['deposit_kept'] is int) return 'Hoàn khách';
  if (meta['refund'] case num n when n > 0) return 'Hoàn khách';
  if (meta['cash_due'] case num n when n > 0) return 'Cần thu thêm';
  return 'Chênh lệch';
}
