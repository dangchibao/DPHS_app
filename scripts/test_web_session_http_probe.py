import http.client
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import tempfile
from threading import Thread
import unittest
from unittest.mock import patch

from web_session_http_probe import MODES, ProbeHandler, ProbeServer


class ProbeTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory(prefix='nt-session-http-QA-')
        self.addCleanup(self.folder.cleanup)
        Path(self.folder.name, 'index.html').write_text('QA only', encoding='utf-8')
        self.server = ProbeServer(('127.0.0.1', 0), self.folder.name)
        self.thread = Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.stop)
        self.quiet = patch.object(ProbeHandler, 'log_message')
        self.quiet.start()
        self.addCleanup(self.quiet.stop)

    def stop(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5)
        self.assertFalse(self.thread.is_alive())

    def request(self, path, method='GET', headers=None):
        connection = http.client.HTTPConnection('127.0.0.1', self.server.server_port, timeout=5)
        try:
            connection.request(method, path, headers=headers or {})
            response = connection.getresponse()
            return response.status, response.read()
        finally:
            connection.close()

    def test_response_is_held_until_explicit_release(self):
        with ThreadPoolExecutor(max_workers=1) as executor:
            for mode in MODES:
                with self.subTest(mode=mode):
                    logout = mode == 'logout'
                    held = executor.submit(self.request,
                        f'/qa/{mode}/auth/{"logout" if logout else "me"}',
                        'POST' if logout else 'GET', {'Authorization': 'Bearer qa-old'})
                    self.assertEqual(self.request(f'/qa/{mode}/started')[0], 200)
                    self.assertFalse(held.done())
                    self.assertEqual(self.request(f'/qa/{mode}/release', 'POST')[0], 200)
                    status, body = held.result(timeout=5)
                    self.assertEqual(status, 401)
                    if mode == 'current-html':
                        self.assertIn(b'<html>', body)
                    else:
                        self.assertEqual(json.loads(body)['error'], 'Expired QA session')
                    self.assertEqual(self.request(f'/qa/{mode}/auth/{"logout" if logout else "me"}',
                        'POST' if logout else 'GET', {'Authorization': 'Bearer qa-old'})[0], 409)
        events = json.loads(self.request('/qa/results')[1])['events']
        for mode in MODES:
            self.assertEqual([e['action'] for e in events if e['mode'] == mode],
                ['started', 'released', 'returned_401'])

    def test_unknown_routes_identity_and_early_release_are_rejected(self):
        self.assertEqual(self.request('/')[1], b'QA only')
        self.assertEqual(self.request('/qa/not-a-case/started')[0], 404)
        self.assertEqual(self.request('/qa/verify/auth/me')[0], 403)
        self.assertEqual(self.request('/qa/verify/release', 'POST')[0], 409)
        self.assertEqual(json.loads(self.request('/qa/results')[1])['events'], [])

    def test_non_loopback_bind_is_rejected(self):
        with self.assertRaises(ValueError):
            ProbeServer(('0.0.0.0', 0), self.folder.name)


if __name__ == '__main__':
    unittest.main()
