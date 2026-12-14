import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ngoc_thanh_pos/features/web/web_invoice_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDF hóa đơn Web dựng được từ dữ liệu chi tiết', () async {
    final bytes = await buildWebInvoicePdf({
      'document': {
        'code': 'HD-CN01-WEB-20261206-001',
        'type': 'HD',
        'issued_at': '2026-12-06T03:00:00.000Z',
        'customer_name': 'Cô Mai',
        'customer_phone': '0988',
        'user_name': 'Chủ',
        'subtotal': 300000,
        'discount': 10000,
        'total': 290000,
        'school_year': '2026–2027',
        'metadata_json': jsonEncode({
          'student_name': 'Bé An',
          'class_name': '1A',
          'school_name': 'Trường Hoa Mai',
          'combo_snapshots': [
            {'name': 'Bộ hè', 'price': 150000, 'quantity': 1},
          ],
        }),
      },
      'lines': [
        {
          'name': 'Áo',
          'size': 'M',
          'color': 'Trắng',
          'unit': 'cái',
          'quantity': 3,
          'unit_price': 100000,
          'discount': 10000,
        },
      ],
      'payments': [
        {'direction': 'receive', 'amount': 200000},
      ],
      'outstanding': 90000,
    });
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
    if (const bool.fromEnvironment('WRITE_REPORT_QA')) {
      const root = String.fromEnvironment(
        'REPORT_QA_DIR',
        defaultValue: '../artifacts',
      );
      final directory = await Directory('$root/output/pdf')
          .create(recursive: true);
      await File('${directory.path}/hoa-don-web-mau.pdf').writeAsBytes(bytes);
    }
  });
}
