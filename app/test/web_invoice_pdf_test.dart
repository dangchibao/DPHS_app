import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ngoc_thanh_pos/features/web/web_invoice_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDF đổi size và hoàn tiền có hàng trả và mã gốc', () async {
    for (final exchange in [true, false]) {
      final bytes = await buildWebInvoicePdf({
        'document': {
          'code': 'DT-CN01-A2-20261215-007',
          'type': 'DT',
          'issued_at': '2026-12-15T05:00:00Z',
          'total': exchange ? 0 : 90000,
          'customer_name': 'Khách mẫu',
          'user_name': 'Thu ngân',
          'metadata_json': jsonEncode({
            'original_code': 'HD-CN01-WEB-20261214-029',
            'reason': exchange ? 'Đổi áo từ M sang L' : 'Trả áo',
            'returned_value': 125000,
            'replacement_value': exchange ? 125000 : 0,
            'debt_offset': exchange ? 0 : 35000,
            'refund': exchange ? 0 : 90000,
            'cash_due': exchange ? 0 : -90000,
          }),
        },
        'returned_lines': [
          {
            'name': 'Áo sơ mi học sinh',
            'size': 'M',
            'color': 'Trắng',
            'quantity': 1,
            'credit': 125000,
          },
        ],
        'lines': [
          if (exchange)
            {
              'name': 'Áo sơ mi học sinh',
              'size': 'L',
              'color': 'Trắng',
              'unit': 'cái',
              'quantity': 1,
              'unit_price': 125000,
              'discount': 0,
            },
        ],
        'payments': [
          if (!exchange) {'direction': 'refund', 'amount': 90000},
        ],
      });
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      if (const bool.fromEnvironment('WRITE_REPORT_QA')) {
        const root = String.fromEnvironment(
          'REPORT_QA_DIR',
          defaultValue: '../artifacts',
        );
        final dir = await Directory('$root/output/pdf').create(recursive: true);
        await File('${dir.path}/${exchange ? 'doi-size' : 'tra-hang'}.pdf')
            .writeAsBytes(bytes);
      }
    }
  });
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
