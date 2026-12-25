import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ngoc_thanh_pos/features/web/web_invoice_pdf.dart';

/// Lưu lại tệp để xem bằng mắt khi chạy với `--dart-define=WRITE_REPORT_QA=true`.
Future<void> _keep(String name, List<int> bytes) async {
  if (!const bool.fromEnvironment('WRITE_REPORT_QA')) return;
  const root = String.fromEnvironment(
    'REPORT_QA_DIR',
    defaultValue: '../artifacts',
  );
  final dir = await Directory('$root/output/pdf').create(recursive: true);
  await File('${dir.path}/$name.pdf').writeAsBytes(bytes);
}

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
      await _keep(exchange ? 'doi-size' : 'tra-hang', bytes);
    }
  });
  test('Phiếu đặt may in ngày hẹn, yêu cầu và số đo', () async {
    const measurements = {
      'chest': 855,
      'waist': 700,
      'hips': 900,
      'shirt_length': 600,
      'trousers_length': 905,
      'shoulder': 400,
      'height': 1500,
      'weight': 40500,
    };
    expect(tailorMeasurementRows(measurements), [
      ['Ngực', '85,5 cm', 'Eo', '70 cm'],
      ['Mông', '90 cm', 'Dài áo', '60 cm'],
      ['Dài quần', '90,5 cm', 'Vai', '40 cm'],
      ['Chiều cao', '150 cm', 'Cân nặng', '40,5 kg'],
    ]);
    expect(tailorMeasurementRows({'chest': 800, 'waist': null}), [
      ['Ngực', '80 cm', '', ''],
    ]);
    expect(tailorMeasurementRows(null), isEmpty);
    for (final (name, meta, cancelled) in [
      ('dat-may', {'measurements': measurements}, false),
      ('dat-may-da-huy', {'measurements': measurements}, true),
      // Đơn cũ thiếu số đo vẫn in được.
      ('dat-may-cu', <String, Object?>{}, false),
    ]) {
      final bytes = await buildWebInvoicePdf({
        'document': {
          'code': 'MR-CN01-WEB-20261220-004',
          'type': 'MR',
          'issued_at': '2026-12-20T03:00:00Z',
          'subtotal': 350000,
          'discount': 0,
          'total': 350000,
          'customer_name': 'Chị Hà',
          'customer_phone': '0977000111',
          'user_name': 'Chủ',
          'metadata_json': jsonEncode({
            'tailoring': {
              'due_date': '2026-12-30',
              'option_labels': ['Thêu tên', 'Túi áo'],
              'notes': 'Rộng hơn ở vai',
              ...meta,
            },
          }),
        },
        'lines': [
          {
            'name': 'Áo sơ mi học sinh',
            'size': 'May riêng',
            'color': 'Trắng',
            'unit': 'cái',
            'quantity': 2,
            'unit_price': 175000,
            'discount': 0,
          },
        ],
        'payments': [
          {'direction': 'receive', 'amount': 200000},
        ],
        'events': [
          if (cancelled) {'type': 'CANCELLED'},
        ],
        'outstanding': cancelled ? 0 : 150000,
      });
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      await _keep(name, bytes);
    }
  });
  test('Phiếu hủy đơn may in tiền trả lại và phần giữ lại', () async {
    final bytes = await buildWebInvoicePdf({
      'document': {
        'code': 'DT-CN01-WEB-20261225-002',
        'type': 'DT',
        'issued_at': '2026-12-25T03:00:00Z',
        'total': 80000,
        'customer_name': 'Chị Hà',
        'customer_phone': '0977000111',
        'user_name': 'Chủ',
        'metadata_json': jsonEncode({
          'original_code': 'MR-CN01-WEB-20261220-004',
          'reason': 'Khách đổi ý',
          'void_original': true,
          'returned_value': 230000,
          'replacement_value': 0,
          'debt_offset': 150000,
          'refund': 80000,
          'cash_due': -80000,
          'deposit_kept': 120000,
        }),
      },
      'returned_lines': [
        {
          'name': 'Áo sơ mi học sinh',
          'size': 'May riêng',
          'color': 'Trắng',
          'quantity': 2,
          'credit': 230000,
        },
      ],
      'lines': <Object?>[],
      'payments': [
        {'direction': 'refund', 'amount': 80000},
      ],
    });
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    await _keep('huy-don-may', bytes);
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
