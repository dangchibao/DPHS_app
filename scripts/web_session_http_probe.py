"""Loopback-only HTTP gate for the Flutter Web session QA entrypoint."""
import json
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Event, Lock

MODES = ('logout', 'verify', 'current-json', 'current-html')


class ProbeServer(ThreadingHTTPServer):
    def __init__(self, address, directory):
        if address[0] != '127.0.0.1':
            raise ValueError('QA server must bind loopback')
        self.gates = {mode: (Event(), Event()) for mode in MODES}
        self.events = []
        self.events_lock = Lock()
        super().__init__(address, partial(ProbeHandler, directory=str(directory)))

    def record(self, mode, action):
        with self.events_lock:
            self.events.append({'mode': mode, 'action': action})


class ProbeHandler(SimpleHTTPRequestHandler):
    def answer(self, status, payload, content_type='application/json'):
        data = payload.encode() if isinstance(payload, str) else json.dumps(payload).encode()
        self.send_response(status)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == '/qa/results':
            with self.server.events_lock:
                events = list(self.server.events)
            self.answer(200, {'events': events})
            return
        if not self.path.startswith('/qa/'):
            super().do_GET()
            return
        self.route()

    def do_POST(self):
        self.route()

    def route(self):
        parts = self.path.split('/')
        if len(parts) < 4 or parts[1] != 'qa' or parts[2] not in MODES:
            self.answer(404, {'error': 'Unknown QA route'})
            return
        mode, route = parts[2], '/'.join(parts[3:])
        started, release = self.server.gates[mode]
        if route == 'started' and self.command == 'GET':
            self.answer(200 if started.wait(5) else 504, {'started': started.is_set()})
        elif route == 'release' and self.command == 'POST':
            if not started.is_set():
                self.answer(409, {'error': 'No pending request'})
                return
            self.server.record(mode, 'released')
            release.set()
            self.answer(200, {'released': True})
        elif (route, self.command) == (
            ('auth/logout', 'POST') if mode == 'logout' else ('auth/me', 'GET')
        ):
            if self.headers.get('Authorization') != 'Bearer qa-old':
                self.answer(403, {'error': 'Unexpected QA identity'})
                return
            if started.is_set():
                self.answer(409, {'error': 'QA case already used; restart server'})
                return
            self.server.record(mode, 'started')
            started.set()
            if not release.wait(10):
                self.server.record(mode, 'timeout')
                self.answer(504, {'error': 'QA release timeout'})
                return
            self.server.record(mode, 'returned_401')
            if mode == 'current-html':
                self.answer(401, '<html>Unauthorized</html>', 'text/html')
            else:
                self.answer(401, {'error': 'Expired QA session'})
        else:
            self.answer(404, {'error': 'Unknown QA route'})


if __name__ == '__main__':
    directory = Path(__file__).resolve().parents[1] / 'app/build/web-session-http-probe'
    if not (directory / 'index.html').is_file():
        raise SystemExit('Build the isolated HTTP QA entrypoint first')
    with ProbeServer(('127.0.0.1', 8084), directory) as server:
        print('Session HTTP QA only: http://127.0.0.1:8084', flush=True)
        server.serve_forever()
