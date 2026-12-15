import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'web_ops_widgets.dart';

String _money(int v) => vnd(v);

String _when(Object? iso) => dayText(iso);

/// Dựng PDF hóa đơn từ dữ liệu chi tiết của `/web/invoices?id=`.
Future<Uint8List> buildWebInvoicePdf(Map<String, Object?> data) async {
  final doc = Map<String, Object?>.from(data['document'] as Map);
  final lines = rowsOf(data, 'lines'), payments = rowsOf(data, 'payments');
  final meta = documentMetadata(doc);
  final ref = DocumentRef(doc['code']);
  final isReturn = doc['type'] == 'DT';
  final returned = rowsOf(data, 'returned_lines');
  final cancelled = rowsOf(data, 'events').any((e) => e['type'] == 'CANCELLED');
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
  );
  final pdf = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  final paid = payments
      .where((p) => p['direction'] == 'receive')
      .fold<int>(0, (n, p) => n + intOf(p['amount']));
  final refunded = payments
      .where((p) => p['direction'] == 'refund')
      .fold<int>(0, (n, p) => n + intOf(p['amount']));
  final title = switch ('${doc['type']}') {
    'DT' =>
      meta['void_original'] == true
          ? 'PHIẾU HỦY HÓA ĐƠN'
          : 'PHIẾU ĐỔI / TRẢ HÀNG',
    'MR' => 'PHIẾU ĐẶT MAY',
    _ => 'HÓA ĐƠN BÁN HÀNG',
  };
  final customer = '${doc['customer_name'] ?? ''}';
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(22),
      build: (_) => [
        pw.Center(
          child: pw.Text(
            'ĐỒNG PHỤC NGỌC THANH',
            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Center(
          child: pw.Text(
            '$title${ref.recognized ? '  ${ref.number}' : ''}',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
        ),
        if (cancelled)
          pw.Center(
            child: pw.Text(
              'ĐÃ HỦY',
              style: pw.TextStyle(
                color: PdfColors.red800,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        pw.SizedBox(height: 8),
        pw.Container(
          color: PdfColors.blue50,
          padding: const pw.EdgeInsets.all(7),
          width: double.infinity,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                [
                  _when(doc['issued_at']),
                  if (ref.recognized) ref.location,
                ].join('   ·   '),
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 10,
                ),
              ),
              pw.Text(
                'Mã đầy đủ: ${ref.code}',
                style: const pw.TextStyle(fontSize: 9),
              ),
              if (isReturn && meta['original_code'] != null)
                pw.Text(
                  'Chứng từ gốc: ${meta['original_code']}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        if (isReturn && meta['reason'] != null)
          pw.Text('Lý do: ${meta['reason']}'),
        if (meta['school_name'] != null)
          pw.Text('Trường: ${meta['school_name']}'),
        if (meta['student_name'] != null)
          pw.Text(
            'Học sinh: ${meta['student_name']} · Lớp ${meta['class_name']} · ${doc['school_year']}',
          ),
        if (customer.isNotEmpty)
          pw.Text(
            'Khách: $customer${'${doc['customer_phone'] ?? ''}'.isEmpty ? '' : ' · ${doc['customer_phone']}'}',
          ),
        pw.Text('Nhân viên: ${doc['user_name'] ?? ''}'),
        pw.SizedBox(height: 10),
        for (final combo in (meta['combo_snapshots'] as List? ?? const []))
          pw.Text(
            'Combo: ${(combo as Map)['name']} ×${combo['quantity']} · ${_money(intOf(combo['price']) * intOf(combo['quantity']))}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        if (isReturn) ...[
          pw.Text(
            'Hàng khách trả',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          if (returned.isEmpty) pw.Text('Chưa có chi tiết hàng trả.'),
          if (returned.isNotEmpty)
            pw.TableHelper.fromTextArray(
              headers: ['Sản phẩm / size / màu', 'SL', 'Giá trị trả'],
              data: [
                for (final l in returned)
                  [
                    '${l['name']} · ${l['size']} · ${l['color']}',
                    '${l['quantity']}',
                    _money(intOf(l['credit'])),
                  ],
              ],
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellPadding: const pw.EdgeInsets.all(5),
              cellAlignments: {
                1: pw.Alignment.center,
                2: pw.Alignment.centerRight,
              },
            ),
          if (lines.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text(
              'Hàng giao thay thế',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ],
        ],
        if (lines.isNotEmpty)
          pw.TableHelper.fromTextArray(
            cellAlignments: {
              1: pw.Alignment.center,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
            },
            headers: [
              'Sản phẩm / size / màu',
              'SL',
              'Đơn giá',
              'Giảm',
              'Thành tiền',
            ],
            data: [
              for (final l in lines)
                [
                  '${l['name']}\n${l['size']} · ${l['color']} · ${l['unit']}',
                  '${l['quantity']}',
                  _money(intOf(l['unit_price'])),
                  _money(intOf(l['discount'])),
                  _money(
                    intOf(l['quantity']) * intOf(l['unit_price']) -
                        intOf(l['discount']),
                  ),
                ],
            ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.all(5),
          ),
        pw.SizedBox(height: 10),
        if (isReturn) ...[
          pw.Text('Giá trị hàng trả: ${_money(intOf(meta['returned_value']))}'),
          if (lines.isNotEmpty)
            pw.Text(
              'Giá trị hàng đổi: ${_money(intOf(meta['replacement_value']))}',
            ),
          if (intOf(meta['debt_offset']) > 0)
            pw.Text('Cấn nợ gốc: ${_money(intOf(meta['debt_offset']))}'),
        ] else ...[
          pw.Text('Tiền hàng: ${_money(intOf(doc['subtotal']))}'),
          if (intOf(doc['discount']) > 0)
            pw.Text('Giảm giá: ${_money(intOf(doc['discount']))}'),
        ],
        if (meta['price_list_name'] != null)
          pw.Text('Bảng giá: ${meta['price_list_name']}'),
        if (meta['promotion_name'] != null)
          pw.Text(
            'Ưu đãi: ${meta['promotion_name']} · ${_money(intOf(meta['promotion_discount']))}',
          ),
        pw.Text(
          '${isReturn ? settlementLabel(meta).toUpperCase() : 'TỔNG CỘNG'}: ${_money(intOf(doc['total']))}',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
        ),
        if (!isReturn || paid > 0) pw.Text('Đã thu: ${_money(paid)}'),
        if (refunded > 0) pw.Text('Đã hoàn: ${_money(refunded)}'),
        if (intOf(data['outstanding']) > 0)
          pw.Text('Còn nợ: ${_money(intOf(data['outstanding']))}'),
        pw.SizedBox(height: 16),
        pw.Center(child: pw.Text('Cảm ơn quý phụ huynh!')),
      ],
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${context.pagesCount > 1 ? '${ref.code}    ·    ' : ''}${context.pageNumber}/${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
    ),
  );
  return pdf.save();
}

/// Xem trước PDF hóa đơn; in qua hộp thoại in của trình duyệt hoặc lưu file.
Future<void> showWebInvoicePdf(
  BuildContext context,
  Map<String, Object?> data,
) async {
  final bytes = await buildWebInvoicePdf(data);
  final code = '${(data['document'] as Map)['code']}';
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: SizedBox(
        width: 760,
        height: 680,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    DocumentRef(code).title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Printing.layoutPdf(
                      name: code,
                      onLayout: (_) async => bytes,
                    ),
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('In'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () =>
                        Printing.sharePdf(bytes: bytes, filename: '$code.pdf'),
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
}
