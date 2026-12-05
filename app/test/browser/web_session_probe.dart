import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/auth/permissions.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/web/web_session.dart';

const useHttp = bool.fromEnvironment('SESSION_HTTP_PROBE');

// Entrypoint QA riêng, không được import từ lib/main.dart.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final checks = runChecks();
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: FutureBuilder<List<String>>(
            future: checks,
            builder: (context, snapshot) => ListView(
              children: [
                const Text('Kiểm thử phiên Web · QA cục bộ'),
                Text(
                  snapshot.hasError
                      ? 'LỖI: ${snapshot.error}'
                      : snapshot.hasData
                      ? 'ĐẠT: ${snapshot.data!.length}/4 tình huống'
                      : 'Đang kiểm thử…',
                ),
                for (final result in snapshot.data ?? <String>[])
                  Text('ĐẠT · $result'),
                const Text(
                  useHttp
                      ? 'HTTP loopback thật · Danh tính QA · Không ghi cloud'
                      : 'HTTP giả lập · Không tài khoản thật · Không ghi cloud',
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<List<String>> runChecks() async {
  final results = <String>[];
  final now = DateTime.utc(2026, 11, 29);
  final identity = <String, Object?>{
    'user': {'id': 'qa-owner', 'name': 'Chủ QA', 'role': 'owner'},
    'store_id': 'qa-store',
    'device_id': 'qa-web',
    'expires_at': now.add(const Duration(hours: 1)).toIso8601String(),
  };
  for (final mode in ['logout', 'verify', 'current-json', 'current-html']) {
    final started = Completer<void>();
    final reply = Completer<http.Response>();
    final api = useHttp
        ? CloudApi('${Uri.base.origin}/qa/$mode')
        : CloudApi(
            'https://fixture.test',
            client: MockClient((request) {
              require(
                request.headers['Authorization'] == 'Bearer qa-old',
                'Sai token request',
              );
              started.complete();
              return reply.future;
            }),
          );
    final session = WebSession(api, clock: () => now);
    api.token = 'qa-old';
    session.accept(identity);
    try {
      final Future<void> pending;
      if (mode == 'logout') {
        pending = session.logout();
      } else if (mode == 'verify') {
        pending = session.verify();
      } else {
        pending = () async {
          try {
            await api.send('/auth/me');
          } on CloudError catch (e) {
            require(e.status == 401, 'Sai mã HTTP');
            return;
          }
          throw StateError('Request 401 không bị từ chối');
        }();
      }
      if (useHttp) {
        final status = await http
            .get(Uri.parse('${Uri.base.origin}/qa/$mode/started'))
            .timeout(const Duration(seconds: 5));
        require(status.statusCode == 200, 'Server chưa nhận request');
      } else {
        await started.future.timeout(const Duration(seconds: 5));
      }
      final relogin = mode == 'logout' || mode == 'verify';
      if (relogin) {
        api.token = 'qa-new';
        session.accept(identity);
      }
      if (useHttp) {
        final release = await http
            .post(Uri.parse('${Uri.base.origin}/qa/$mode/release'))
            .timeout(const Duration(seconds: 5));
        require(release.statusCode == 200, 'Không nhả được phản hồi QA');
      } else {
        reply.complete(
          http.Response(
            mode == 'current-html'
                ? '<html>Unauthorized</html>'
                : jsonEncode({'error': 'Expired'}),
            401,
          ),
        );
      }
      await pending.timeout(const Duration(seconds: 5));
      if (relogin) {
        require(
          session.active && api.token == 'qa-new',
          'Phiên mới bị xóa bởi $mode cũ',
        );
        require(session.can(Permission.reports), 'Phiên mới mất quyền báo cáo');
      } else {
        require(
          !session.active && session.user == null && api.token == null,
          'Phiên hiện tại không bị thu hồi',
        );
        require(!session.can(Permission.reports), 'Phiên hết hạn vẫn có quyền');
      }
      results.add(switch (mode) {
        'logout' => 'Logout cũ trả 401 không xóa phiên mới',
        'verify' => 'Xác minh cũ trả 401 không xóa phiên mới',
        'current-json' => '401 JSON phiên hiện tại thu hồi quyền',
        _ => '401 HTML phiên hiện tại thu hồi quyền',
      });
    } finally {
      session.dispose();
      api.close();
    }
  }
  return results;
}
