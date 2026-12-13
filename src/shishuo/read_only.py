"""Bounded read-only Shishuo RPC transport; no import, inference or provisioning."""
import base64
import json
import re
import socket
import time
import urllib.error
import urllib.parse
import urllib.request


class ShishuoUnavailable(RuntimeError):
    pass


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class ShishuoReader:
    """Host-owned credential; only named, fixed read operations are exposed."""
    def __init__(self, endpoint, username, password):
        url = urllib.parse.urlsplit(endpoint)
        if (url.scheme != 'http' or url.hostname != '127.0.0.1'
                or url.port is None or url.username is not None
                or url.password is not None or url.path not in ('', '/')
                or url.query or url.fragment):
            raise ValueError('Expected an explicit loopback HTTP endpoint.')
        if username != 'lfo_shishuo_ro' or not isinstance(password, str) or not password:
            raise ValueError('Expected dedicated Shishuo reader credential.')
        self._url = 'http://127.0.0.1:%d/rpc' % url.port
        self._auth = base64.b64encode((username + ':' + password).encode('utf-8')).decode('ascii')
        self._opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), _NoRedirect())

    def read_import_marker(self, expected_fingerprint, timeout_ms=1500):
        if not isinstance(expected_fingerprint, str) or not re.fullmatch(r'[0-9a-f]{64}', expected_fingerprint):
            raise ValueError('Expected a pinned corpus fingerprint.')
        if type(timeout_ms) is not int or not 1 <= timeout_ms <= 1500:
            raise ValueError('Timeout must be 1..1500 ms.')
        deadline = time.monotonic() + timeout_ms / 1000.0
        return self._check_marker(expected_fingerprint, deadline)

    def _check_marker(self, expected_fingerprint, deadline):
        rows = self._read_rows('SELECT fingerprint,status FROM kg_import:v58;', {}, deadline)
        if (len(rows) != 1 or rows[0].get('fingerprint') != expected_fingerprint
                or rows[0].get('status') != 'complete'):
            raise ShishuoUnavailable('Invalid or unexpected Shishuo corpus marker.')
        return {'fingerprint': expected_fingerprint, 'status': 'complete'}

    def _read_rows(self, sql, variables, deadline):
        rows = self._read_result(sql, variables, deadline)
        if any(not isinstance(row, dict) for row in rows):
            raise ShishuoUnavailable('Invalid Shishuo query response.')
        return rows

    def _read_result(self, sql, variables, deadline):
        # Internal transport for host-owned fixed SELECT statements only.
        body = json.dumps({'id': 1, 'method': 'query', 'params': [sql, variables]},
                          separators=(',', ':'), ensure_ascii=False).encode('utf-8')
        req = urllib.request.Request(self._url, data=body, headers={
            'Authorization': 'Basic ' + self._auth,
            'Accept': 'application/json', 'Content-Type': 'application/json; charset=utf-8',
            'Surreal-NS': 'research', 'Surreal-DB': 'shishuo',
            'Surreal-Auth-NS': 'research', 'Surreal-Auth-DB': 'shishuo'}, method='POST')
        try:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError('Shishuo read timed out.')
            with self._opener.open(req, timeout=remaining) as reply:
                raw = reply.read(65537)
        except (socket.timeout, TimeoutError):
            raise TimeoutError('Shishuo read timed out.') from None
        except (urllib.error.URLError, OSError):
            raise ShishuoUnavailable('Shishuo read unavailable.') from None
        # Cooperative deadline, not a hard end-to-end cancellation guarantee.
        if time.monotonic() >= deadline:
            raise TimeoutError('Shishuo read timed out.')
        if len(raw) > 65536:
            raise ShishuoUnavailable('Shishuo response exceeds size limit.')
        try:
            response = json.loads(raw.decode('utf-8'))
            if not isinstance(response, dict) or response.get('id') != 1 or 'error' in response:
                raise ValueError()
            results = response['result']
            if not isinstance(results, list) or len(results) != 1 or results[0]['status'] != 'OK':
                raise ValueError()
            rows = results[0]['result']
            if not isinstance(rows, list):
                raise ValueError()
        except (ValueError, KeyError, TypeError, UnicodeError):
            raise ShishuoUnavailable('Invalid Shishuo query response.') from None
        return rows
