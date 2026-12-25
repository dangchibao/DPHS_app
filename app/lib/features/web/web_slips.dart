import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'web_ops_widgets.dart';

/// Thông tin cửa hàng in trên phiếu, chủ sửa ở trang Cửa hàng & máy.
class SlipStore {
  const SlipStore({
    this.name = '',
    this.address = '',
    this.phone = '',
    this.note = '',
  });
  SlipStore.of(Map<String, Object?> data)
    : name = [data['name'], data['code']].whereType<String>().join(' - '),
      address = '${data['address'] ?? ''}',
      phone = '${data['phone'] ?? ''}',
      note = '${data['slip_note'] ?? ''}';
  final String name, address, phone, note;

  /// Mất mạng lúc này không chặn việc in, phiếu chỉ thiếu địa chỉ.
  static Future<SlipStore> load(OpsClient client) async {
    try {
      return SlipStore.of(await client.get('/web/store'));
    } catch (_) {
      return const SlipStore();
    }
  }

  String get closing => note.isEmpty ? 'Cảm ơn quý phụ huynh!' : note;
}

Future<pw.Document> slipDocument() async => pw.Document(
  theme: pw.ThemeData.withFont(
    base: pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    ),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf')),
  ),
);

/// Tên, địa chỉ và điện thoại ở đầu mọi phiếu.
List<pw.Widget> slipHeader(SlipStore store) => [
  pw.Center(
    child: pw.Text(
      'ĐỒNG PHỤC NGỌC THANH',
      style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
    ),
  ),
  for (final line in [
    store.address,
    if (store.phone.isNotEmpty) 'Điện thoại: ${store.phone}',
  ])
    if (line.isNotEmpty)
      pw.Center(
        child: pw.Text(
          line,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 9),
        ),
      ),
  pw.SizedBox(height: 6),
];

/// Nhiều trang thì mỗi trang ghi lại mã để không lẫn phiếu.
pw.Widget slipFooter(pw.Context context, String code) => pw.Align(
  alignment: pw.Alignment.centerRight,
  child: pw.Text(
    '${context.pagesCount > 1 && code.isNotEmpty ? '$code    ·    ' : ''}${context.pageNumber}/${context.pagesCount}',
    style: const pw.TextStyle(fontSize: 8),
  ),
);

class SlipTable {
  const SlipTable(this.headers, this.rows, {this.title = '', this.right});
  final String title;
  final List<String> headers;
  final List<List<String>> rows;

  /// Các cột căn phải. Mặc định mọi cột trừ cột đầu.
  final Set<int>? right;
}

/// Nội dung một phiếu khổ A5, tách khỏi cách dựng PDF.
class Slip {
  const Slip({
    required this.title,
    this.code = '',
    this.info = const [],
    this.tables = const [],
    this.totals = const [],
    this.total,
    this.remarks = const [],
    this.signatures = const [],
    this.forCustomer = false,
    this.cancelled = false,
  });
  final String title, code;
  final List<String> info, remarks, signatures;
  final List<SlipTable> tables;
  final List<(String, String)> totals;

  /// Dòng tổng in đậm, đứng sau các dòng [totals].
  final (String, String)? total;

  /// Phiếu giao cho khách thì in thêm lời nhắn cuối phiếu.
  final bool forCustomer;

  /// Phiếu không còn hiệu lực, in chữ đỏ dưới tên phiếu.
  final bool cancelled;

  String get name => code.isEmpty ? title : DocumentRef(code).title;
}

Future<Uint8List> buildSlip(Slip slip, SlipStore store) async {
  final pdf = await slipDocument(), ref = DocumentRef(slip.code);
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(22),
      build: (_) => [
        ...slipHeader(store),
        pw.Center(
          child: pw.Text(
            '${slip.title}${ref.recognized ? '  ${ref.number}' : ''}',
            style: bold.copyWith(fontSize: 14),
          ),
        ),
        if (slip.cancelled)
          pw.Center(
            child: pw.Text(
              'ĐÃ HỦY',
              style: bold.copyWith(color: PdfColors.red800),
            ),
          ),
        if (slip.code.isNotEmpty)
          pw.Center(
            child: pw.Text(
              'Mã đầy đủ: ${ref.code}',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
        pw.SizedBox(height: 8),
        for (final line in slip.info) pw.Text(line),
        for (final table in slip.tables) ...[
          pw.SizedBox(height: 8),
          if (table.title.isNotEmpty) pw.Text(table.title, style: bold),
          pw.TableHelper.fromTextArray(
            headers: table.headers,
            data: table.rows,
            headerStyle: bold.copyWith(fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.all(5),
            columnWidths: {0: const pw.FlexColumnWidth(2)},
            defaultColumnWidth: const pw.FlexColumnWidth(),
            cellAlignments: {
              for (var i = 1; i < table.headers.length; i++)
                if (table.right?.contains(i) ?? true)
                  i: pw.Alignment.centerRight,
            },
          ),
        ],
        pw.SizedBox(height: 8),
        for (final (label, value) in slip.totals) pw.Text('$label: $value'),
        if (slip.total case (final label, final value))
          pw.Text('$label: $value', style: bold.copyWith(fontSize: 13)),
        for (final line in slip.remarks)
          pw.Text(line, style: const pw.TextStyle(fontSize: 9)),
        if (slip.signatures.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          // Chừa chỗ ký ngay dưới tên, không tách chữ ký sang trang khác.
          pw.Container(
            height: 64,
            alignment: pw.Alignment.topCenter,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [for (final person in slip.signatures) pw.Text(person)],
            ),
          ),
        ],
        if (slip.forCustomer) ...[
          pw.SizedBox(height: 10),
          pw.Center(
            child: pw.Text(store.closing, textAlign: pw.TextAlign.center),
          ),
        ],
      ],
      footer: (context) => slipFooter(context, slip.code),
    ),
  );
  return pdf.save();
}

/// Phiếu thu công nợ: một khoản khách trả, trừ vào một hoặc nhiều hóa đơn.
Slip collectionSlip({
  required String customer,
  String phone = '',
  required Object? at,
  required Object? method,
  required String collector,
  required List<Map<String, Object?>> lines,
  int? remaining,
}) => Slip(
  title: 'PHIẾU THU TIỀN',
  info: [
    'Thời gian: ${dayText(at)}',
    'Khách: $customer${phone.isEmpty ? '' : ' · $phone'}',
    'Hình thức: ${method == 'bank' ? 'chuyển khoản' : 'tiền mặt'}',
    if (collector.isNotEmpty) 'Người thu: $collector',
  ],
  tables: [
    SlipTable(
      const ['Hóa đơn', 'Thu lần này', 'Còn nợ'],
      [
        for (final l in lines)
          ['${l['code']}', vnd(intOf(l['amount'])), vnd(intOf(l['remaining']))],
      ],
    ),
  ],
  total: ('ĐÃ THU', vnd(lines.fold<int>(0, (n, l) => n + intOf(l['amount'])))),
  remarks: [
    if (remaining != null) 'Tổng khách còn nợ cửa hàng: ${vnd(remaining)}',
  ],
  signatures: const ['Người nộp tiền', 'Người thu tiền'],
  forCustomer: true,
);

/// Phiếu giữ hàng từ `/web/reservations?id=`.
Slip reservationSlip(Map<String, Object?> data) {
  final doc = Map<String, Object?>.from(data['document'] as Map);
  final phone = '${doc['customer_phone'] ?? ''}',
      notes = '${doc['notes'] ?? ''}';
  return Slip(
    title: 'PHIẾU GIỮ HÀNG',
    code: '${doc['code']}',
    info: [
      'Khách: ${doc['customer_name'] ?? ''}${phone.isEmpty ? '' : ' · $phone'}',
      'Lập lúc: ${dayText(doc['issued_at'])}',
      'Giữ đến: ${dayText(doc['expires_at'])}',
      if (notes.isNotEmpty) 'Ghi chú: $notes',
    ],
    tables: [
      SlipTable(
        const ['Sản phẩm / size / màu', 'SL', 'Đơn giá', 'Thành tiền'],
        [
          for (final l in rowsOf(data, 'lines'))
            [
              '${l['name']}\n${l['size']} · ${l['color']} · ${l['unit']}',
              '${l['quantity']}',
              vnd(intOf(l['unit_price'])),
              vnd(intOf(l['unit_price']) * intOf(l['quantity'])),
            ],
        ],
      ),
    ],
    total: ('BÁO GIÁ', vnd(intOf(doc['total']))),
    remarks: const [
      'Chưa thu tiền. Giá bán tính theo ngày nhận hàng. Quá hạn giữ, hàng được bán cho khách khác.',
    ],
    forCustomer: true,
  );
}

/// Phiếu chuyển kho để giao kèm hàng. Chưa nhận thì để trống cột đếm.
/// [cancelled] là ngày, người và lý do hủy, để trống khi phiếu còn hiệu lực.
Slip transferSlip({
  required String code,
  required Object? at,
  required String from,
  required String to,
  String notes = '',
  required List<Map<String, Object?>> items,
  Map<String, int>? received,
  String cancelled = '',
}) => Slip(
  title: 'PHIẾU CHUYỂN KHO',
  code: code,
  cancelled: cancelled.isNotEmpty,
  info: [
    'Thời gian: ${dayText(at)}',
    'Nơi gửi: $from',
    'Nơi nhận: $to',
    if (notes.isNotEmpty) 'Lý do: $notes',
    if (cancelled.isNotEmpty) cancelled,
  ],
  tables: [
    SlipTable(
      const ['Sản phẩm / size / màu', 'SL gửi', 'SL nhận'],
      [
        for (final i in items)
          [
            '${i['name']} · ${i['size']} · ${i['color']}',
            '${i['quantity']}',
            received == null ? '' : '${received['${i['variant_id']}'] ?? 0}',
          ],
      ],
    ),
  ],
  total: (
    'TỔNG SỐ GỬI',
    '${items.fold<int>(0, (n, i) => n + intOf(i['quantity']))}',
  ),
  signatures: const ['Người giao', 'Người nhận'],
);

/// Phiếu có số liệu giả để chủ xem trước phần đầu và lời nhắn cuối phiếu.
final sampleSlip = Slip(
  title: 'PHIẾU MẪU',
  info: const ['Khách: Khách mẫu', 'Phiếu này chỉ để xem trước.'],
  tables: [
    SlipTable(
      const ['Sản phẩm / size / màu', 'SL', 'Đơn giá', 'Thành tiền'],
      [
        ['Áo sơ mi mẫu\nM · Trắng · cái', '2', vnd(125000), vnd(250000)],
      ],
    ),
  ],
  total: ('TỔNG', vnd(250000)),
  forCustomer: true,
);

/// Danh sách `items_json` của phiếu chuyển kho.
List<Map<String, Object?>> slipItems(Object? json) {
  try {
    return [
      for (final r in jsonDecode('$json') as List)
        Map<String, Object?>.from(r as Map),
    ];
  } catch (_) {
    return [];
  }
}

Future<void> showSlip(BuildContext context, OpsClient client, Slip slip) async {
  final bytes = await buildSlip(slip, await SlipStore.load(client));
  if (!context.mounted) return;
  await showSlipPdf(
    context,
    title: slip.name,
    file: slip.code.isEmpty ? slip.title : slip.code,
    bytes: bytes,
  );
}

/// Xem trước PDF; in qua hộp thoại in của trình duyệt hoặc lưu tệp.
Future<void> showSlipPdf(
  BuildContext context, {
  required String title,
  required String file,
  required Uint8List bytes,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    child: SizedBox(
      width: 760,
      height: 680,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => Printing.layoutPdf(
                        name: file,
                        onLayout: (_) async => bytes,
                      ),
                      icon: const Icon(Icons.print_outlined),
                      label: const Text('In'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => Printing.sharePdf(
                        bytes: bytes,
                        filename: '$file.pdf',
                      ),
                      icon: const Icon(Icons.save_alt),
                      label: const Text('Lưu PDF'),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: PdfPreview(
              build: (_) => bytes,
              allowPrinting: false,
              allowSharing: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
            ),
          ),
        ],
      ),
    ),
  ),
);
