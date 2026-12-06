import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/reports/online_reports_page.dart';

// QA riêng: dùng màn báo cáo thật, không gọi cloud hoặc tạo file xuất thật.
void main() => runApp(const MaterialApp(home: ReportReloadProbe()));

class ReportReloadProbe extends StatefulWidget {
  const ReportReloadProbe({super.key});
  @override
  State<ReportReloadProbe> createState() => _ReportReloadProbeState();
}

class _ReportReloadProbeState extends State<ReportReloadProbe> {
  int reads = 0, exports = 0;
  late final api = CloudApi(
    'https://fixture.test',
    client: MockClient((request) async {
      const stores = [
        {'id': 'qa-store', 'code': 'NT-QA', 'name': 'Cửa hàng kiểm thử'},
      ];
      if (request.headers['Authorization'] != 'Bearer qa-report') {
        return http.Response('{"error":"Sai danh tính QA"}', 401);
      }
      if (request.url.path == '/reports/daily' && ++reads == 2) {
        return http.Response(
          jsonEncode({'error': 'QA: Không tải được báo cáo mới. Thử lại.'}),
          503,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      final revenue = reads < 3 ? 200000 : 330000;
      final row = {
        'store_id': 'qa-store',
        'day': '2026-11-29',
        'school_year': '',
        'school_id': '',
        'metrics': {
          'revenue': '$revenue',
          'cost': '80000',
          'quantity': '1',
          'payment_in': '$revenue',
          'payment_out': '0',
          'invoices': '1',
        },
      };
      final Object data = switch (request.url.path) {
        '/reports/options' => {
          'stores': stores,
          'schools': [],
          'can_all_stores': false,
        },
        '/reports/daily' => {
          'rows': [row],
          'next_cursor': null,
          'feed_cursor': 'qa',
          'stores': stores,
        },
        '/reports/details' => {'rows': [], 'next_cursor': null},
        '/reports/refresh' => {
          'rows': [row],
          'generated_at': '2026-11-29T00:00:00Z',
        },
        _ => throw StateError('Request QA ngoài phạm vi'),
      };
      return http.Response(
        jsonEncode(data),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  )..token = 'qa-report';

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const Text(
          'QA báo cáo · Lần tải thứ hai lỗi503 · HTTP giả lập · Không dữ liệu thật',
        ),
        Text('Xuất thử: $exports lần · Không tạo file'),
        Expanded(
          child: OnlineReportsPage(
            api: api,
            storeId: 'qa-store',
            clock: () => DateTime.utc(2026, 11, 29),
            exportAction: (_, _, _) async {
              setState(() => exports++);
            },
          ),
        ),
      ],
    ),
  );
}
