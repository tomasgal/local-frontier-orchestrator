"""Portable Windows host for the G26 native adapter. No LFO dependencies."""
import argparse
import ctypes
import ipaddress
import json
import os
from pathlib import Path
import stat
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from libzim.reader import Archive
from native import Fault, Local, clean, safe, sha, window
if not Path(__file__).with_name('kkm_evidence.py').is_file():
    import sys
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'src'))
from kkm_evidence import exact, passages

VERSION = '0.1.0'
SCOPES = ('HOST_ONLY', 'HOST_LAN_VPN')
BRANCHES = ('wikipedia', 'kiwix')
PORTS = {'kiwix': 8092, 'web': 8096, 'api': 8097}


def locality(path):
    """Classify before opening. Reject unknown drives, device paths and reparse points."""
    if os.name != 'nt' or not path.is_absolute() or '..' in path.parts or str(path).startswith(('\\\\?', '\\\\.')):
        raise Fault('unknown_locality')
    kind = ctypes.windll.kernel32.GetDriveTypeW(str(path.anchor))
    if kind == 4 or path.drive.startswith('\\\\'):
        return 'NETWORK'
    if kind not in (2, 3, 5, 6):
        raise Fault('unknown_locality')
    for item in [*reversed(path.parents), path]:
        if item.lstat().st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            raise Fault('unknown_locality')
    return 'HOST'


def metadata(a, key):
    return a.get_metadata(key).decode('utf8') if key in a.metadata_keys else ''


class Library:
    def __init__(self, directories, allow_network=False):
        if not isinstance(directories, list) or not directories or type(allow_network) is not bool:
            raise ValueError('Specify directories and an explicit network policy')
        self.books = {}
        for folder in directories:
            root = Path(folder)
            store = locality(root)
            if store == 'NETWORK' and not allow_network:
                raise Fault('network_storage_disabled')
            for path in sorted(root.glob('*.zim')):
                if locality(path) != store:
                    raise Fault('unknown_locality')
                archive = Archive(str(path))
                uid = str(archive.uuid)
                name = metadata(archive, 'Name')
                edition = dict(uuid=uid, edition_id=uid, source_id=sha((name or uid).encode()),
                               title=metadata(archive, 'Title'), languages=metadata(archive, 'Language').split(','),
                               date=metadata(archive, 'Date'), variant=metadata(archive, 'Flavour'),
                               license=metadata(archive, 'License') or 'unknown', representations=['zim:' + uid],
                               capabilities=dict(fulltext=archive.has_fulltext_index, title=archive.has_title_index))
                if uid in self.books and self.books[uid][1] == 'HOST':
                    continue
                self.books[uid] = (path, store, edition, name.startswith('wikipedia_') or
                                   'wikipedia' in metadata(archive, 'Title').casefold())
        if not self.books:
            raise ValueError('No ZIM archives found')
        self.revision = str(int(sha(json.dumps(sorted((k, v[1]) for k, v in self.books.items())).encode())[:14], 16))

    def eligible(self, scope, filters):
        if scope not in SCOPES or set(filters) - {'edition_ids', 'languages'}:
            raise Fault('unsupported_scope')
        for uid, (path, store, e, wiki) in self.books.items():
            if scope == 'HOST_ONLY' and store != 'HOST':
                continue
            if 'edition_ids' in filters and uid not in filters['edition_ids']:
                continue
            if 'languages' in filters and not set(e['languages']).intersection(filters['languages']):
                continue
            yield uid

    def adapter(self, scope, allowed):
        def open_book(uid):
            if uid not in allowed:
                raise Fault('not_in_scope')
            path, store, _, _ = self.books[uid]
            if (scope == 'HOST_ONLY' and store != 'HOST') or locality(path) != store:
                raise Fault('not_in_scope')
            a = Archive(str(path))
            if str(a.uuid) != uid:
                raise Fault('edition_changed')
            return a
        return Local(open_book)

    def locator(self, uid, path):
        return dict(edition_id=uid, source_id=self.books[uid][2]['source_id'],
                    representation_id='zim:' + uid, entry_path=safe(path))

    def search(self, branch, args, allowed, adapter, deadline):
        if branch not in BRANCHES or args.get('topic'):
            return dict(state='not_searched', reason='unsupported_branch_or_filter')
        q = args['q']
        limit, maximum = args.get('limit', 5), args.get('max_editions', 5)
        if not isinstance(q, str) or not q.strip() or len(q) > 600 or not 1 <= limit <= 12 or not 1 <= maximum <= 50:
            raise Fault('invalid_request')
        wiki = branch == 'wikipedia'
        ids = [uid for uid in allowed if not wiki or self.books[uid][3]]
        if not ids:
            return dict(state='not_searched', reason='no_eligible_editions')
        rows, outcomes = [], []
        partial = len(ids) > maximum
        for uid in ids[:maximum]:
            store = self.books[uid][1]
            try:
                if time.monotonic() >= deadline:
                    raise Fault('timeout')
                hits = (adapter.title if wiki else adapter.search)(uid, q, limit, 0)
                for hit in hits:
                    hit['locator'] = self.locator(uid, hit.pop('entry_path'))
                rows.append(hits)
                state = 'ok'
            except (Fault, OSError, RuntimeError) as exc:
                state = exc.code if isinstance(exc, Fault) else 'unavailable'
                partial = True
            outcomes.append(dict(edition_id=uid, store=store, state=state))
        items = [group[i] for i in range(limit) for group in rows if i < len(group)][:limit]
        data = dict(candidates=items, state='candidate_pending' if items else 'unresolved') if wiki else dict(items=items)
        return dict(state='partial' if partial else 'returned', response=dict(
            status='partial' if partial else 'complete', data=data, outcomes=outcomes,
            no_match=not items and not partial, coverage_complete=not partial, errors=[]))

    def handle(self, op, body, scope):
        if body['version'] != VERSION or scope not in SCOPES:
            raise Fault('incompatible')
        args = body['args']
        ms = body.get('timeout_ms', 30000)
        if type(ms) is not int or not 1 <= ms <= 120000:
            raise Fault('invalid_timeout')
        deadline = time.monotonic() + ms / 1000
        if body.get('revision', self.revision) != self.revision:
            raise Fault('revision_changed')
        filters = dict(args.get('scope', {}))
        if args.get('language'):
            filters['languages'] = [args['language']]
        ids = list(self.eligible(scope, filters))
        native = self.adapter(scope, ids)
        result = dict(version=VERSION, request_id=body['request_id'], final=True, operation=op,
                      revision=self.revision, status='complete', errors=[], truncated=False, locality_scope=scope)
        if op == 'health':
            branches = ['kiwix']
            if any(self.books[uid][3] for uid in ids):
                branches.append('wikipedia')
            result['data'] = dict(service='KKM', catalog='ok', snapshot_revision=self.revision,
                                  scope_contract='kkm.locality/1', branches=branches, eligible=len(ids),
                                  evidence='kkm.evidence/1')
        elif op == 'evidence':
            if (set(args) - {'q','need','language','limit','scope','max_editions'} or
                    not isinstance(args['need'], str) or len(args['need']) > 600 or
                    type(args['limit']) != int or not 1 <= args['limit'] <= 8):
                raise Fault('invalid_request')
            branch = self.search('wikipedia', dict(args, limit=8), ids, native, deadline)
            response = branch.get('response', {})
            rows = response.get('data', {}).get('candidates', [])
            row = exact(rows, args['q'])
            data = dict(schema='kkm.evidence/1', fragments=[], outcomes=response.get('outcomes', []))
            if rows and not row:
                data['state'] = 'candidate_pending'
            if branch['state'] != 'returned' or (rows and not row):
                result['status'] = 'partial'
            if row:
                loc = row['locator']
                uid = loc['edition_id']
                if time.monotonic() >= deadline:
                    raise Fault('timeout')
                raw, mime, actual = native.read(uid, loc['entry_path'])
                if not mime.startswith('text/html'):
                    raise Fault('text_unavailable')
                data.update(locator=loc, title=row['title'], fragments=passages(raw[:1048576], args['need'], args['limit']),
                            provenance=dict(origin_uuid=uid, origin_path=actual, entry_sha256=sha(raw),
                                            revision=self.revision, store=self.books[uid][1], method='native'))
                if len(raw) > 1048576 or not data['fragments']:
                    result['status'] = 'partial'
            result['data'] = data
        elif op in ('editions', 'sources'):
            limit = args.get('limit', 100)
            result['data'] = dict(items=[self.books[u][2] for u in ids[:limit]])
            result['truncated'] = len(ids) > limit
        elif op == 'knowledge':
            names = args['sources']
            if not isinstance(names, list) or not 1 <= len(names) <= 5 or len(set(names)) != len(names):
                raise Fault('invalid_sources')
            results = {b: self.search(b, args, ids, native, deadline) for b in names}
            result['data'] = dict(schema='kkm.knowledge/1', requested_sources=names, results=results)
            if any(b['state'] != 'returned' for b in results.values()):
                result['status'] = 'partial'
        elif op == 'retrieve':
            loc = args['locator']
            uid, path = loc['edition_id'], loc['entry_path']
            if uid not in ids or loc != self.locator(uid, path):
                raise Fault('not_in_scope')
            raw, mime, actual = native.read(uid, path)
            text = raw.decode('utf8', errors='replace') if mime.startswith('text/') else None
            if mime.startswith('text/html'):
                text = clean(text)
            bounds = {k: args[k] for k in ('form','offset','max_chars','byte_offset','max_bytes') if k in args}
            data = window(raw, mime, text, **bounds)
            data.update(locator=loc, provenance=dict(origin_uuid=uid, origin_path=actual, entry_sha256=sha(raw),
                        revision=self.revision, store=self.books[uid][1], method='native'))
            result['data'] = data
            result['truncated'] = any(data.get(k, {}).get('truncated') for k in ('raw', 'derived'))
        else:
            raise Fault('unsupported_operation')
        return result


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.server.interface != 'web' or self.path != '/':
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'text/html; charset=utf-8')
        self.end_headers()
        self.wfile.write(Path(__file__).with_name('index.html').read_bytes())

    def do_POST(self):
        body = {}
        try:
            self.connection.settimeout(5)
            if not self.path.startswith('/v0/') or self.headers.get_content_type() != 'application/json':
                raise Fault('invalid_request')
            if self.server.interface == 'web' and self.path != '/v0/knowledge':
                raise Fault('unsupported_operation')
            length = int(self.headers['Content-Length'])
            if not 0 < length <= 65536:
                raise Fault('invalid_request')
            body = json.loads(self.rfile.read(length))
            scope = self.headers.get('X-KKM-Scope', 'HOST_ONLY')
            if scope == 'HOST_ONLY' and not ipaddress.ip_address(self.client_address[0]).is_loopback:
                raise Fault('remote_endpoint')
            if not self.server.slots.acquire(False):
                raise Fault('busy')
            try:
                result = self.server.library.handle(self.path[4:], body, scope)
            finally:
                self.server.slots.release()
            payload = json.dumps(result, ensure_ascii=False).encode()
            if len(payload) > 4194304:
                raise Fault('limit_exceeded')
            code = 200
        except Exception as exc:
            code = 400
            payload = json.dumps(dict(version=VERSION, request_id=body.get('request_id') if isinstance(body, dict) else None,
                            status='failed', final=True, errors=[dict(code=exc.code if isinstance(exc, Fault) else 'invalid_request')])).encode()
        self.send_response(code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('config', type=Path)
    parser.add_argument('interface', choices=PORTS)
    opts = parser.parse_args()
    cfg = json.loads(opts.config.read_text(encoding='utf-8-sig'))
    interface = cfg.get(opts.interface, {})
    bind = str(ipaddress.IPv4Address(interface.get('bind', '127.0.0.1')))
    ip = ipaddress.ip_address(bind)
    if not ip.is_loopback and not any(ip in ipaddress.ip_network(n) for n in
            ('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '100.64.0.0/10')):
        raise ValueError('Specify a private interface address')
    port = interface.get('port', PORTS[opts.interface])
    if not 1 <= port <= 65535:
        raise ValueError('Invalid port')
    lib = Library(cfg['directories'], cfg.get('allow_network_storage', False))
    if opts.interface == 'kiwix':
        exe = Path(interface['executable'])
        if not exe.is_absolute() or not exe.is_file():
            raise ValueError('Set an absolute kiwix-serve executable')
        return subprocess.call([str(exe), '--address='+bind, '--port='+str(port),
                                *(str(book[0]) for book in lib.books.values())])
    with ThreadingHTTPServer((bind, port), Handler) as server:
        server.library, server.interface = lib, opts.interface
        server.slots = threading.BoundedSemaphore(4)
        server.serve_forever()


if __name__ == '__main__':
    raise SystemExit(main())
