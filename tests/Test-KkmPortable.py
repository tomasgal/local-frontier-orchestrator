"""Run with the isolated Windows KKM interpreter and a one-ZIM test directory."""
import json
from pathlib import Path
import socket
import subprocess
import sys
import threading
import tempfile
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest.mock import patch

root = Path(__file__).resolve().parents[1]
package, directory = map(Path, sys.argv[1:3])
sys.path[:0] = [str(package), str(root / 'src')]
from service import Library, Handler, Fault, locality
import kkm_client as client


class Incompatible(BaseHTTPRequestHandler):
    seen = []

    def log_message(self, *args):
        pass

    def do_POST(self):
        self.seen.append(self.path)
        body = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps(dict(version='0.1.0', request_id=body['request_id'], final=True,
            operation='health', revision='3', status='complete', data=dict(service='KKM', catalog='ok',
            snapshot_revision='3', branches=['kiwix']))).encode())


@contextmanager
def serve(handler, lib, address='127.0.0.1'):
    with ThreadingHTTPServer((address, 0), handler) as server:
        server.verify_request = lambda request, peer: peer[0] == address
        server.library, server.interface = lib, 'api'
        server.slots = threading.BoundedSemaphore(4)
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            yield 'http://' + address + ':' + str(server.server_port)
        finally:
            server.shutdown()
            worker.join()


def ask(endpoint, scope='HOST_ONLY', branch='kiwix'):
    return client.run(dict(endpoint=endpoint, scope=scope, op='g11', timeout_ms=5000,
                           args=dict(sources=[branch], q='Mars', limit=2)))


def rejects(fn):
    try:
        fn()
    except (ValueError, Fault):
        return
    raise AssertionError('Expected rejection')


lib = Library([str(directory)])
assert len(lib.books) == 1

# Simulate optional service capabilities without installing extra backends.
for branch, row, label in [
    ('semantic', dict(title='Mars', snippet='Mars is a planet.', locator=dict(edition_id='edition', entry_path='Mars')), 'search snippet'),
    ('calibre', dict(id=1, title='Mars', authors='Author'), 'metadata only'),
    ('bibliotheca', dict(locator=dict(work='work', graph_revision='1', node_id='n'),
                          node=dict(epistemic_status='candidate', properties={})), 'historical graph candidate')]:
    health = lib.handle('health', dict(version='0.1.0', request_id='test', args={}), 'HOST_ONLY')
    health['data']['branches'] = [branch]
    inner = dict(status='complete', coverage_complete=True, outcomes=[dict(state='ok', store='HOST')],
                 data=dict(items=[row]))
    result = dict(status='complete', revision=lib.revision, locality_scope='HOST_ONLY',
                  data=dict(schema='kkm.knowledge/1', requested_sources=[branch],
                            results={branch: dict(state='returned', response=inner)}))
    with patch.object(client, 'exchange', side_effect=[health, result]) as exchange:
        hit = ask('http://127.0.0.1:8097', branch=branch)['hits'][0]
        assert label in hit['attribution'] and exchange.call_args.args[4]['sources'] == [branch]
    del health['data']['eligible']
    with patch.object(client, 'exchange', return_value=health) as exchange:
        rejects(lambda: ask('http://127.0.0.1:8097', branch=branch))
        assert exchange.call_count == 1
print('PASS scoped optional branch fixtures and missing eligibility denial')
if len(sys.argv) == 5:
    mapped = Path(sys.argv[4])
    assert locality(mapped) == 'NETWORK'
    rejects(lambda: Library([str(mapped)]))
    with serve(Handler, lib, sys.argv[3]) as lan:
        rejects(lambda: ask(lan))
        remote_hits = ask(lan, 'HOST_LAN_VPN')
        assert remote_hits['hits'] and 'REMOTE_API' in remote_hits['stores']
    print('PASS private interface, same host, and real mapped drive denial')
with serve(Handler, lib) as endpoint, serve(Incompatible, None) as bad, socket.socket() as blocked:
    blocked.bind(('127.0.0.1', 0))
    missing = 'http://127.0.0.1:' + str(blocked.getsockname()[1])
    subprocess.run(['powershell.exe', '-NoProfile', '-File', str(root/'tests/Test-KkmSettings.ps1'),
                    endpoint, bad, missing, str(directory.parent)], check=True)
    rejects(lambda: ask(bad))
    assert Incompatible.seen == ['/v0/health', '/v0/health']
    for invalid in ['https://example.invalid:8097','http://127.0.0.1:8097/path',
                    'http://user@127.0.0.1:8097','http://8.8.8.8:8097']:
        rejects(lambda: client.target(invalid, 'HOST_LAN_VPN'))
    remote = 'http://10.0.0.1:8097'
    with patch.object(client, 'exchange', side_effect=AssertionError('unexpected network')):
        rejects(lambda: ask(remote))
    assert client.target(remote, 'HOST_LAN_VPN')[2] == 8097
    payload = dict(endpoint=endpoint, scope='HOST_ONLY')
    query = dict(q='Mars', sources=['wikipedia'], need='planet', evidence=True, limit=2)
    with patch.object(client, 'exchange', wraps=client.exchange) as wire:
        direct = client.run(dict(payload, op='g11', args=query))
        assert [c.args[3] for c in wire.call_args_list] == ['health', 'evidence']
    assert direct['hits'] and direct['stores'] == ['HOST']
    assert 'planet' in direct['hits'][0]['text'].lower()
    assert direct['details'][0]['origin']['entry_sha256']
    # A previous portable server has scope proof but no Evidence API.
    original = client.exchange
    def previous(*args):
        response = original(*args)
        if args[3] == 'health':
            response['data'].pop('evidence')
        return response
    with patch.object(client, 'exchange', side_effect=previous) as wire:
        fallback = client.run(dict(payload, op='g11', args=query))
        assert [c.args[3] for c in wire.call_args_list] == ['health', 'knowledge', 'retrieve']
    assert fallback == direct
    article = client.run(dict(payload, op='g11', article=True, args=dict(q='Mars', sources=['kiwix'], limit=2)))
    assert article['hits'] and article['details'] and article['stores'] == ['HOST']
    assert all('#p' in h['locator'] and len(h['text'].split()) >= 6 for h in article['hits'])
    print('PASS native and compatibility evidence parity, scoped Mars passages')
    result = client.run(dict(payload, op='knowledge', args=dict(q='Mars', sources=['kiwix'])))
    item = result['data']['results']['kiwix']['response']['data']['items'][0]
    ev = client.run(dict(payload, op='evidence', args=dict(locator=item['locator'])))
    assert 'Mars' in ev['retrieval']['data']['derived']['text']
    assert ev['retrieval']['data']['provenance']['entry_sha256']
    # Only the isolated catalog binding changes. The real ZIM remains read-only.
    uid, book = next(iter(lib.books.items()))
    with tempfile.TemporaryDirectory(dir=directory.parent) as tmp:
        missing_book = Path(tmp) / 'missing.zim'
        corrupt = Path(tmp) / 'corrupt.zim'
        corrupt.write_bytes(b'not a ZIM archive')
        for path in (missing_book, corrupt):
            with patch.dict(lib.books, {uid: (path, *book[1:])}):
                result = ask(endpoint)
                assert result['status'] == 'partial' and not result['hits']
    with patch.object(lib, 'revision', '9999'):
        stale = client.exchange(client.target(endpoint, 'HOST_ONLY'), 'HOST_ONLY',
                                ev['retrieval']['revision'], 'retrieve', dict(locator=item['locator']), 2000)
        assert stale['status'] == 'failed' and stale['errors'][0]['code'] == 'revision_changed'
    connect = socket.socket.connect
    def offline(sock, address):
        assert address[0] == '127.0.0.1', 'unexpected non-loopback connection'
        return connect(sock, address)
    with patch.object(socket.socket, 'connect', offline):
        assert ask(endpoint)['hits']
    print('PASS missing, corrupt, stale revision, loopback-only recovery')
    with patch('service.locality', return_value='NETWORK'):
        rejects(lambda: Library([str(directory)]))
        network = Library([str(directory)], True)
        with serve(Handler, network) as mapped:
            with patch('service.Archive', side_effect=AssertionError('archive opened')) as opener:
                denied = ask(mapped)
                assert denied['status'] == 'partial' and not denied['hits']
                assert not opener.called
            allowed = ask(mapped, 'HOST_LAN_VPN')
            assert allowed['hits'] and allowed['stores'] == ['NETWORK']
        assert ask(endpoint)['status'] == 'partial'  # location changed after catalogue creation
    with patch('service.locality', side_effect=Fault('unknown_locality')):
        assert ask(endpoint, 'HOST_LAN_VPN')['status'] == 'partial'
    print('PASS native search, exact read, location changes, scope denial before open and compatibility')
