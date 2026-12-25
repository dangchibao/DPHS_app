import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../core/money.dart';
import 'attendance_service.dart';

/// Dựng phiếu lương A5 từ một dòng `payroll_runs` đã chốt, dùng chung cho máy
/// bán hàng và Web. Số tiền lấy nguyên từ bản đã chốt, không tính lại.
Future<Uint8List> buildPayrollSlip({
  required String store,
  required Map<String, Object?> run,
}) async {
  final totals = jsonDecode(run['totals_json'] as String) as Map,
      config = jsonDecode(run['config_json'] as String) as Map;
  String money(Object? value) => formatWholeVnd(BigInt.parse('$value'));
  int units(String key) => int.parse('${totals[key]}');
  final pdf = pw.Document(
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      ),
      bold: pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
      ),
    ),
  );
  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(24),
      build: (_) => [
        pw.Text(
          'ĐỒNG PHỤC NGỌC THANH',
          style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(store),
        pw.SizedBox(height: 12),
        pw.Text(
          'PHIẾU LƯƠNG',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('Kỳ ${(run['period_start'] as String).substring(0, 7)}'),
        pw.SizedBox(height: 10),
        pw.Text('Nhân viên: ${run['employee_name']}'),
        pw.Text(
          'Mã phiếu: ${run['id']}',
          style: const pw.TextStyle(fontSize: 8),
        ),
        pw.Text('Phát hành: ${formatDateTime(run['created_at'])}'),
        pw.SizedBox(height: 10),
        if (run['void_reason'] != null)
          pw.Text(
            'ĐÃ HỦY: ${run['void_reason']}',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.red,
            ),
          ),
        if (run['needs_reconcile'] == 1 && run['void_reason'] == null)
          pw.Text(
            'CẦN ĐỐI SOÁT: có giao dịch bổ sung sau khi chốt. Không tự sửa số tiền trên phiếu.',
            style: pw.TextStyle(
              color: PdfColors.red,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        pw.TableHelper.fromTextArray(
          headers: ['Khoản mục', 'Giá trị'],
          data: [
            ['Lương cơ bản', money(config['base_salary'])],
            ['Công ghi nhận', '${daysText(units('attendance_units'))} ngày'],
            [
              'Công tính lương',
              '${daysText(units('paid_units'))} / ${config['standard_days']} ngày',
            ],
            ['Doanh số thuần', money(totals['net_sales'])],
            ['Lương theo công', money(totals['base_pay'])],
            ['Hoa hồng', money(totals['commission_pay'])],
            ['Thưởng doanh số', money(totals['bonus_pay'])],
            ['TỔNG LƯƠNG', money(totals['total_pay'])],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.blue50),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellPadding: const pw.EdgeInsets.all(5),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'Lương theo công và hoa hồng làm tròn xuống VND. Thưởng chỉ lấy bậc cao nhất. Phiếu ghi nhận số lương phát hành, không xác nhận chuyển tiền ngân hàng.',
          style: const pw.TextStyle(fontSize: 9),
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [pw.Text('Người lập'), pw.Text('Nhân viên')],
        ),
      ],
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${context.pageNumber}/${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
    ),
  );
  return pdf.save();
}
