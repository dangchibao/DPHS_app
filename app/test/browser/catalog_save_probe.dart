import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_catalog_page.dart';

// Entrypoint QA: F8 nhả phản hồi giả lập, không được import từ lib/main.dart.
void main() => runApp(const CatalogSaveProbe());

class CatalogSaveProbe extends StatefulWidget {
  const CatalogSaveProbe({super.key});
  @override
  State<CatalogSaveProbe> createState() => _CatalogSaveProbeState();
}

class _CatalogSaveProbeState extends State<CatalogSaveProbe> {
  final row = <String, Object?>{
    'id': '00000000-0000-4000-8000-000000000001',
    'product_id': '00000000-0000-4000-8000-000000000002',
    'name': 'Áo QA',
    'category': 'Áo sơ mi',
    'gender': 'Unisex',
    'school_level': 'Tiểu học',
    'school_year': '2026–2027',
    'size': 'M',
    'color': 'Trắng',
    'unit': 'cái',
    'sku': 'QA-SAVE',
    'barcode': null,
    'price': 150000,
    'cost': 80000,
    'quantity': 7,
    'active': 1,
    'product_active': 1,
    'version': 1,
    'product_version': 1,
    'low_stock_threshold': 5,
  };
  int gets = 0;
  final bodies = <String>[];
  Completer<http.Response>? pending;
  late final api = CloudApi(
    'https://fixture.test',
    client: MockClient((request) async {
      if (request.method == 'GET') {
        setState(() => gets++);
        return reply({
          'rows': [row],
          'cursor': '',
          'has_more': false,
        });
      }
      if (pending != null) throw StateError('Có request QA chưa được nhả');
      setState(() {
        bodies.add(request.body);
        pending = Completer<http.Response>();
      });
      return pending!.future;
    }),
  );

  http.Response reply(Object data, [int status = 200]) => http.Response(
    jsonEncode(data),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  void release() {
    final waiting = pending;
    if (waiting == null) return;
    if (bodies.length == 1) {
      waiting.complete(
        reply({'error': 'QA: Lỗi503, thử lại giữ nguyên biểu mẫu.'}, 503),
      );
    } else {
      final body = jsonDecode(bodies.last) as Map;
      for (final record in body['records'] as List) {
        final value = record['row'] as Map;
        if (record['table'] == 'products') {
          row['name'] = value['name'];
          row['product_version'] = value['version'];
        } else if (record['table'] == 'product_variants') {
          row['price'] = value['price'];
          row['version'] = value['version'];
        }
      }
      waiting.complete(
        reply({
          'acknowledged': [body['id']],
        }),
      );
    }
    setState(() => pending = null);
  }

  @override
  void dispose() {
    pending?.complete(reply({'error': 'QA disposed'}, 503));
    api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.f8): release},
    child: MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const Text(
              'QA danh mục · F8: lần đầu503, lần sauACK · Không cloud/dữ liệu thật',
            ),
            Text(
              'POST ${bodies.length} · GET $gets · Payload retry: ${bodies.length < 2
                  ? 'chưa kiểm'
                  : bodies.first == bodies.last
                  ? 'giống nhau'
                  : 'KHÁC'}',
            ),
            Expanded(
              child: WebCatalogPage(
                api: api,
                storeId: 'qa-store',
                deviceId: 'qa-web',
                userId: 'qa-owner',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
