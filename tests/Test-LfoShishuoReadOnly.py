"""Synthetic loopback transport acceptance; no real corpus or credential."""
import base64
import json
from pathlib import Path
import sys
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'src' / 'shishuo'))
from read_only import ShishuoReader, ShishuoUnavailable

FP = 'a' * 64


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        self.server.requests.append((self.path, request, dict(self.headers.items())))
        mode = self.server.mode
        if mode == 'redirect':
            self.send_response(302)
            self.send_header('Location', '/unexpected')
            self.end_headers()
            return
        if mode == 'denied':
            self.send_response(403)
            self.end_headers()
            return
        raw = json.dumps({'id': 1, 'result': [{'status': 'OK' if mode != 'sql_error' else 'ERR',
                          'result': [{'fingerprint': FP if mode != 'mismatch' else 'b' * 64,
                                      'status': 'loading' if mode == 'loading' else 'complete'}]}]}).encode()
        if mode == 'oversize':
            raw = b'x' * 65537
        if mode == 'malformed':
            raw = b'not-json'
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(raw)


class ReaderTests(unittest.TestCase):
    def setUp(self):
        self.server = HTTPServer(('127.0.0.1', 0), Handler)
        self.server.mode = 'ok'
        self.server.requests = []
        self.thread = threading.Thread(target=self.server.serve_forever, kwargs={'poll_interval': .01}, daemon=True)
        self.thread.start()
        self.endpoint = 'http://127.0.0.1:%d' % self.server.server_port
        self.reader = ShishuoReader(self.endpoint, 'lfo_shishuo_ro', 'synthetic-only')

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()

    def test_marker_and_wire(self):
        self.assertEqual(self.reader.read_import_marker(FP), {'fingerprint': FP, 'status': 'complete'})
        path, req, headers = self.server.requests[0]
        headers = {k.lower(): v for k, v in headers.items()}
        self.assertEqual(path, '/rpc')
        self.assertEqual(req, {'id': 1, 'method': 'query', 'params': ['SELECT fingerprint,status FROM kg_import:v58;', {}]})
        self.assertEqual(headers['surreal-ns'], 'research')
        self.assertEqual(headers['surreal-db'], 'shishuo')
        self.assertEqual(headers['surreal-auth-ns'], 'research')
        self.assertEqual(headers['surreal-auth-db'], 'shishuo')
        self.assertEqual(headers['authorization'], 'Basic ' + base64.b64encode(b'lfo_shishuo_ro:synthetic-only').decode())

    def test_reject_unsafe_endpoint_and_identity(self):
        for endpoint in ['http://example.invalid:18080', 'https://127.0.0.1:18080',
                         self.endpoint + '/other', self.endpoint + '?x=1', 'http://127.0.0.1']:
            with self.subTest(endpoint=endpoint), self.assertRaises(ValueError):
                ShishuoReader(endpoint, 'lfo_shishuo_ro', 'synthetic-only')
        with self.assertRaises(ValueError):
            ShishuoReader(self.endpoint, 'root', 'synthetic-only')
        self.assertFalse(self.server.requests)

    def test_invalid_args(self):
        for value in [0, 1501, True, 1.5]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                self.reader.read_import_marker(FP, value)
        with self.assertRaises(ValueError):
            self.reader.read_import_marker('not-pinned')
        self.assertFalse(self.server.requests)

    def test_fail_closed(self):
        for mode in ['redirect', 'denied', 'sql_error', 'mismatch', 'loading', 'oversize', 'malformed']:
            with self.subTest(mode=mode):
                self.server.mode = mode
                with self.assertRaises(ShishuoUnavailable) as caught:
                    self.reader.read_import_marker(FP)
                self.assertNotIn('synthetic-only', str(caught.exception))
        self.assertEqual(len(self.server.requests), 7)


if __name__ == '__main__':
    unittest.main(verbosity=2)
