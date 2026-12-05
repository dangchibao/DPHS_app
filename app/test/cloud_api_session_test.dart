import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';

void main() {
  for (final kind in ['json', 'media', 'archive']) {
    for (final mode in [
      'current',
      'relogin',
      if (kind != 'archive') 'override',
    ]) {
      test('401 $kind/$mode chỉ thu hồi đúng token đã gửi', () async {
        final started = Completer<void>(), reply = Completer<http.Response>();
        final api = CloudApi(
          'https://fixture.test',
          client: MockClient((req) {
            expect(req.headers['Authorization'], 'Bearer old-fixture');
            started.complete();
            return reply.future;
          }),
        );
        addTearDown(api.close);
        var invalidations = 0;
        api.onUnauthorized = () {
          invalidations++;
          api.token = null;
        };
        api.token = mode == 'override' ? 'new-fixture' : 'old-fixture';
        final override = mode == 'override' ? 'old-fixture' : null;
        final pending = switch (kind) {
          'json' => api.send('/web/catalog', tokenOverride: override),
          'media' => api.mediaBytes('a' * 64, tokenOverride: override),
          _ => api.archiveBytes('00000000-0000-4000-8000-000000000001'),
        };
        final rejected = expectLater(pending, throwsA(isA<CloudError>()));
        await started.future.timeout(const Duration(seconds: 5));
        if (mode == 'relogin') api.token = 'new-fixture';
        reply.complete(http.Response('{"error":"Expired"}', 401));
        await rejected;
        expect(invalidations, mode == 'current' ? 1 : 0);
        expect(api.token, mode == 'current' ? isNull : 'new-fixture');
      });
    }
  }
  for (final authenticated in [false, true]) {
    test('401 không phải JSON: authenticated=$authenticated', () async {
      final api = CloudApi(
        'https://fixture.test',
        client: MockClient(
          (_) async => http.Response('<html>Unauthorized</html>', 401),
        ),
      );
      addTearDown(api.close);
      var invalidations = 0;
      api.token = 'fixture-token';
      api.onUnauthorized = () => invalidations++;
      await expectLater(
        api.send('/auth/me', authenticated: authenticated),
        throwsA(isA<CloudError>()),
      );
      expect(invalidations, authenticated ? 1 : 0);
    });
  }
}
