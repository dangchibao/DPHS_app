import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../tailoring/tailoring_rule.dart';
import 'web_ops_widgets.dart';
import 'web_slips.dart';

String _money(int v) => vnd(v);

/// Số đo của đơn may, mỗi hàng hai cặp nhãn và giá trị cho vừa khổ A5.
List<List<String>> tailorMeasurementRows(Object? measurements) {
  final values = measurements is Map ? measurements : const {};
  final cells = [
    for (final MapEntry(key: field, value: label) in measurementLabels.entries)
      if (values[field] case final int value)
        [
          label,
          '${measurementText(value, field)} ${field == 'weight' ? 'kg' : 'cm'}',
        ],
  ];
  return [
    for (var i = 0; i < cells.length; i += 2)
      [
        ...cells[i],
        ...(i + 1 < cells.length ? cells[i + 1] : const ['', '']),
      ],
  ];
}

String _when(Object? iso) => dayText(iso);

/// Dựng PDF hóa đơn từ dữ liệu chi tiết của `/web/invoices?id=`.
Future<Uint8List> buildWebInvoicePdf(
  Map<String, Object?> data, [
  SlipStore store = const SlipStore(),
]) async {
  final doc = Map<String, Object?>.from(data['document'] as Map);
  final lines = rowsOf(data, 'lines'), payments = rowsOf(data, 'payments');
  final meta = documentMetadata(doc);
  final ref = DocumentRef(doc['code']);
  final isReturn = doc['type'] == 'DT';
  final returned = rowsOf(data, 'returned_lines');
  final tailorCancel = tailorCancelAmounts(meta);
  final tailoring = switch (meta['tailoring']) {
    final Map t when doc['type'] == 'MR' => t,
    _ => null,
  };
  final cancelled = rowsOf(data, 'events').any((e) => e['type'] == 'CANCELLED');
  final pdf = await slipDocument();
  final paid = payments
      .where((p) => p['direction'] == 'receive')
      .fold<int>(0, (n, p) => n + intOf(p['amount']));
  final refunded = payments
      .where((p) => p['direction'] == 'refund')
      .fold<int>(0, (n, p) => n + intOf(p['amount']));
  final title = switch ('${doc['type']}') {
    'DT' =>
      tailorCancel != null
          ? 'PHIẾU HỦY ĐƠN MAY'
          : meta['void_original'] == true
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
        ...slipHeader(store),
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
        if (tailoring != null) ...[
          pw.SizedBox(height: 4),
          pw.Text(
            'Hẹn trả: ${formatDate(tailoring['due_date'])}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
          ),
          if (tailoring['option_labels'] case final List options
              when options.isNotEmpty)
            pw.Text('Yêu cầu: ${options.join(', ')}'),
          if ('${tailoring['notes'] ?? ''}'.isNotEmpty)
            pw.Text('Ghi chú: ${tailoring['notes']}'),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerCount: 0,
            data: tailorMeasurementRows(tailoring['measurements']),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.all(4),
            cellAlignments: {
              1: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
        ],
        pw.SizedBox(height: 10),
        for (final combo in (meta['combo_snapshots'] as List? ?? const []))
          pw.Text(
            'Combo: ${(combo as Map)['name']} ×${combo['quantity']} · ${_money(intOf(combo['price']) * intOf(combo['quantity']))}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        if (isReturn) ...[
          pw.Text(
            tailorCancel == null ? 'Hàng khách trả' : 'Đồ may đã hủy',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          if (returned.isEmpty) pw.Text('Chưa có chi tiết hàng trả.'),
          if (returned.isNotEmpty)
            pw.TableHelper.fromTextArray(
              headers: [
                'Sản phẩm / size / màu',
                'SL',
                if (tailorCancel == null) 'Giá trị trả',
              ],
              data: [
                for (final l in returned)
                  [
                    '${l['name']} · ${l['size']} · ${l['color']}',
                    '${l['quantity']}',
                    if (tailorCancel == null) _money(intOf(l['credit'])),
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
        if (tailorCancel != null)
          for (final (label, value) in tailorCancel)
            pw.Text('$label: ${_money(value)}')
        else if (isReturn) ...[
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
        pw.Center(
          child: pw.Text(store.closing, textAlign: pw.TextAlign.center),
        ),
      ],
      footer: (context) => slipFooter(context, ref.code),
    ),
  );
  return pdf.save();
}

/// Xem trước PDF hóa đơn; in qua hộp thoại in của trình duyệt hoặc lưu file.
Future<void> showWebInvoicePdf(
  BuildContext context,
  OpsClient client,
  Map<String, Object?> data,
) async {
  final bytes = await buildWebInvoicePdf(data, await SlipStore.load(client));
  final code = '${(data['document'] as Map)['code']}';
  if (!context.mounted) return;
  await showSlipPdf(
    context,
    title: DocumentRef(code).title,
    file: code,
    bytes: bytes,
  );
}
