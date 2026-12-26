"""One UTF-8 request on stdin. Numeric endpoints, no redirects, discovery or proxy."""
import http.client
import ipaddress
from urllib.parse import urlsplit
import json
import sys
import time
import uuid

BRANCHES = ('wikipedia', 'kiwix', 'semantic', 'calibre', 'bibliotheca')
OPS = ('health', 'sources', 'editions', 'locations', 'coverage', 'domains',
       'search', 'retrieve', 'knowledge', 'wikilookup', 'gfs')
TEST = '3da62a34-48db-b2ee-4043-b952911f35c4'


def target(endpoint, scope):
    url = urlsplit(endpoint)
    if (scope not in ('HOST_ONLY', 'HOST_LAN_VPN') or url.scheme not in ('https', 'http')
            or url.username is not None or url.path not in ('', '/') or url.query or url.fragment
            or not url.port or any(ord(c) <= 32 for c in endpoint)):
        raise ValueError()
    ip = ipaddress.IPv4Address('127.0.0.1' if url.hostname == 'localhost' else url.hostname)
    if not ip.is_loopback and (scope != 'HOST_LAN_VPN' or not any(ip in ipaddress.ip_network(net)
            for net in ('10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','100.64.0.0/10'))):
        raise ValueError()
    return url.scheme, str(ip), url.port


def exchange(address, scope, revision, op, args, timeout_ms):
    if op not in OPS or not isinstance(args, dict) or type(timeout_ms) != int or not 1 <= timeout_ms <= 120000:
        raise ValueError()
    rid = uuid.uuid4().hex
    envelope = dict(version='0.1.0', request_id=rid, timeout_ms=timeout_ms, args=args)
    if revision:
        envelope['revision'] = revision
    body = json.dumps(envelope, ensure_ascii=False, allow_nan=False).encode()
    if len(body) > 65536:
        raise ValueError()
    scheme, host, port = address
    cls = http.client.HTTPSConnection if scheme == 'https' else http.client.HTTPConnection
    conn = cls(host, port, timeout=timeout_ms / 1000)
    try:
        conn.request('POST', '/v0/' + op, body, {'Content-Type': 'application/json', 'X-KKM-Scope': scope})
        response = conn.getresponse()
        raw = response.read(4194305)
        if len(raw) > 4194304 or response.headers.get_content_type() != 'application/json':
            raise ValueError()
        r = json.loads(raw)
        if (r['version'] != '0.1.0' or r['request_id'] != rid or r['final'] is not True
                or r['status'] not in ('complete', 'partial', 'failed')
                or (r['status'] != 'failed' and
                    (response.status != 200 or (revision and r['revision'] != revision) or r['operation'] != op))):
            raise ValueError()
        return r
    finally:
        conn.close()


def states(part):
    if isinstance(part, list):
        for value in part:
            yield from states(value)
    if not isinstance(part, dict):
        return
    yield part
    # Never interpret article content, graph properties or arbitrary metadata as control fields.
    for k in ('stages', 'attempts', 'outcomes', 'channels', 'response', 'routing', 'interpretation', 'data'):
        if k in part:
            yield from states(part[k])


def degraded(result):
    return any(is_degraded(part) for part in states(result))


def is_degraded(part):
    if (part.get('status') in ('partial', 'failed', 'fallback_raw') or part.get('errors')
            or part.get('state') in ('failed', 'partial', 'skipped', 'not_searched', 'no_fulltext')
            or part.get('degraded') or part.get('fulltext') == 'no_fulltext'):
        return True
    return False


def project(r, branch, limit):
    if r['status'] == 'failed':
        return failure(r)
    if r['data']['schema'] != 'kkm.knowledge/1' or r['data']['requested_sources'] != [branch]:
        raise ValueError()
    b = r['data']['results'][branch]
    inner = b.get('response', {})
    if b['state'] == 'failed' or inner.get('status') == 'failed':
        return failure(inner or b)
    partial = degraded(r) or degraded(b) or b['state'] != 'returned'
    outcomes = inner.get('outcomes', [])
    missing = any(o.get('state') == 'no_fulltext' or o.get('fulltext') == 'no_fulltext'
                  or any(e.get('code') == 'no_fulltext' for e in o.get('errors', [])) for o in states(b))
    if inner and (not inner['coverage_complete'] or any(o['state'] != 'ok' for o in outcomes)):
        partial = True
    hits = []
    seen = set()
    data = inner.get('data', b.get('data'))
    if data is not None:
        if branch in ('wikipedia', 'semantic', 'kiwix') and inner.get('status') not in ('complete', 'partial'):
            raise ValueError()
        rows = data['candidates'] if branch == 'wikipedia' else data['items']
        if not isinstance(rows, list):
            raise ValueError()
        for rank, row in enumerate(rows, 1):
            if rank > limit:
                partial = True
                break
            if branch == 'calibre':
                source, address = 'calibre', str(row['id'])
                label, text = 'metadata only', row['title'] + ' / ' + row['authors']
            elif branch == 'bibliotheca':
                loc, node = row['locator'], row['node']
                source, address = loc['work'] + '@' + loc['graph_revision'], loc['node_id']
                label = 'historical graph ' + node['epistemic_status']
                text = json.dumps(node['properties'], ensure_ascii=False, separators=(',', ':'))
            else:
                loc = row['locator']
                source, address = loc['edition_id'], loc['entry_path']
                if 'page' in loc:
                    address += '#page=' + str(loc['page'])
                if source == TEST or len(address.encode('utf-16-le')) > 512:
                    partial = True
                    continue
                origin = next(iter(row.get('origins', [])), {})
                if origin.get('origin_uuid') and origin.get('origin_path'):
                    source, address = origin['origin_uuid'], origin['origin_path']
                    if origin.get('page'):
                        address += '#page=' + str(origin['page'])
                key = (row.get('origin_group') or source, address, row.get('snippet'))
                if key in seen:
                    continue
                seen.add(key)
                if branch == 'wikipedia':
                    label, text = 'unaccepted candidate title only', row['title']
                    partial = True
                else:
                    label, text = 'search snippet', row['title'] + ' ' + (row.get('snippet') or '')
                    if origin.get('warnings'):
                        label += ' ' + ','.join(origin['warnings'])
                        partial = True
            excerpt = text.encode('utf-16-le')[:2048].decode('utf-16-le', 'ignore')
            if excerpt != text:
                label += ' [truncated]'
                partial = True
            hits.append(dict(text=excerpt, attribution=f'KKM {branch} #{rank} {label}',
                             source_id=source, locator=address, revision=r['revision'], scope='kkm/' + branch))
    elif not partial:
        raise ValueError()
    if not hits and inner and inner.get('no_match') is not True:
        partial = True
    if not partial:
        return dict(status='complete', hits=hits)
    return dict(status='partial', hits=hits, omission='KKM_NO_FULLTEXT' if missing else
                'KKM_CANDIDATE' if branch == 'wikipedia' and hits else 'KKM_PARTIAL')


def failure(r):
    return dict(status='failed', timeout=any(e.get('code') == 'timeout' for e in r.get('errors', [])))


def evidence(locator, timeout_ms=30000, filters=None, *, request):
    """Caller-selected locator only. Keep both wire envelopes for replay."""
    deadline = time.monotonic() + timeout_ms / 1000
    uid = locator['edition_id']
    if uid == TEST:
        raise ValueError()
    scope = dict(filters or {}, edition_ids=[uid])
    meta = request('editions', {'scope': scope}, timeout_ms)
    if meta['status'] != 'complete':
        return meta
    edition, = meta['data']['items']
    if (edition['uuid'] != uid or edition['source_id'] != locator['source_id']
            or locator['representation_id'] not in edition['representations']):
        raise ValueError()
    left = int((deadline - time.monotonic()) * 1000)
    if left < 1:
        raise TimeoutError()
    result = request('retrieve', dict(locator=locator, scope=scope, form='both',
                                      max_chars=1024, max_bytes=4096), left)
    if result['status'] != 'failed' and result['data'].get('locator') != locator:
        raise ValueError()
    return dict(status=result['status'], metadata=meta, retrieval=result,
                license=edition.get('license') or 'unknown')


def inspect_source(op, args, timeout_ms, request):
    """Host-only G11 operations, never advertised as model choices."""
    scope = args['scope']
    if op == 'gfs':
        point = args['point']
        r = request('gfs', dict(point=point, form='derived'), timeout_ms)
        d = r['data']
        if not d.get('data_available') or r['status'] != 'complete':
            if d.get('metadata_available'):
                return dict(status='partial', hits=[], omission='KKM_METADATA_ONLY')
            return failure(r)
        p = d['provenance']
        if p['origin_uuid'] not in scope['edition_ids'] or d['locator']['point'] != point:
            raise ValueError()
        return dict(status='complete', hits=[dict(source_id=p['origin_uuid'],
                    locator=p['origin_path'] + '#' + d['locator']['fragment'], revision=r['revision'],
                    attribution='Historical GFS forecast, not an observation', scope='kkm/gfs',
                    text=json.dumps(dict(point, **d['values']), sort_keys=True))])
    if op == 'read':
        report = evidence(args['locator'], timeout_ms, scope, request=request)
        if report['status'] == 'failed':
            for o in report.get('retrieval', {}).get('outcomes', []):
                if o['state'] == 'text_unavailable' and any(
                        a.get('provenance', {}).get('image_entry') for a in o['attempts']):
                    return dict(status='partial', hits=[], omission='KKM_IMAGE_NO_TRANSCRIPT')
            return failure(report.get('retrieval', report))
        if 'retrieval' not in report:
            return dict(status='partial', hits=[])
        r = report['retrieval']
        data = r['data']
        e = report['metadata']['data']['items'][0]
        loc = data['locator']
        p = data['provenance']
        if p.get('origin_restricted'):
            return dict(status='partial', hits=[], omission='KKM_PARTIAL')
        address = p.get('origin_path') or loc['entry_path']
        page = p.get('page') or loc.get('page')
        if page:
            address += '#page=' + str(page)
        text = data['derived']['text']
        label = f"{e['title']} {e['variant']} {e['date']} {','.join(e['languages'])} derived, license {report['license']}"
        if p.get('warnings'):
            label = ','.join(p['warnings']) + ' ' + label
        excerpt = text.encode('utf-16-le')[:2048].decode('utf-16-le', 'ignore')
        cut = data['derived']['truncated'] or excerpt != text
        if cut:
            label += ' [truncated]'
        hits = [dict(source_id=p.get('origin_uuid') or e['uuid'], locator=address, revision=r['revision'],
                     attribution=label, text=excerpt, scope='kkm/edition')]
        if cut or degraded(r) or p.get('warnings'):
            return dict(status='partial', hits=hits, omission='KKM_TRUNCATED' if cut else 'KKM_PARTIAL')
        return dict(status='complete', hits=hits)
    r = request(op, {} if op == 'health' else dict(scope=scope, limit=args['limit']), timeout_ms)
    if r['status'] == 'failed':
        return failure(r)
    rows = [r['data']] if op == 'health' else r['data']['items']
    hits = []
    partial = degraded(r) or r['truncated']
    for row in rows:
        fields = {k: row[k] for k in ('service', 'catalog', 'snapshot_revision', 'degraded', 'scope_contract', 'branches',
                  'title', 'type', 'languages', 'variant', 'date', 'capabilities') if k in row}
        hits.append(dict(source_id='kkm', locator=row.get('edition_id') or row.get('source_id') or op,
                         revision=r['revision'], attribution='KKM '+op+' metadata only',
                         text=json.dumps(fields, ensure_ascii=False), scope='kkm/catalog'))
    return dict(status='partial' if partial else 'complete', hits=hits)


def probe_branches(data, request):
    if data['scope_contract'] == 'legacy-blocked' or data.get('eligible') == 0:
        return []
    if 'branches' in data:
        names = data['branches']
        if not isinstance(names, list) or not all(isinstance(n, str) for n in names):
            raise ValueError()
        return [b for b in BRANCHES if b in names]
    # G26 has no branch manifest. Only the manual, explicitly trusted probe
    # uses this fixed public term. Never send a conversation or return probe hits.
    r = request('knowledge', dict(q='Aristotle', sources=list(BRANCHES), limit=1,
                                  max_editions=1, interpretation=dict(mode='raw')))
    if r['status'] == 'failed' or r['data']['schema'] != 'kkm.knowledge/1':
        return []
    results = r['data']['results']
    available = []
    for name in BRANCHES:
        b = results.get(name, {})
        response = b.get('response', b)
        if (b.get('state') == 'returned' and isinstance(response.get('data'), dict)
                and not degraded(b) and not any(p.get('state') in
                    ('denied', 'forbidden', 'unavailable', 'unsupported', 'not_in_scope') for p in states(b))):
            available.append(name)
    return available


def run(payload):
    payload = payload.copy()
    scope = payload.pop('scope')
    endpoint = payload.pop('endpoint')
    trusted = payload.pop('trusted_legacy_endpoint', None)
    address = target(endpoint, scope)
    timeout = payload.get('timeout_ms', 30000)
    deadline = time.monotonic() + timeout / 1000
    health = exchange(address, scope, None, 'health', {}, min(timeout, 2000))
    data = health['data']
    revision = health['revision']
    if (health['status'] != 'complete' or data['service'] != 'KKM' or data['catalog'] != 'ok'
            or not isinstance(revision, str) or not revision.isdigit() or len(revision) > 18
            or data['snapshot_revision'] != revision):
        raise ValueError()
    legacy = 'scope_contract' not in data and 'locality_scope' not in health
    if legacy:
        if not isinstance(data.get('backends'), list) or not data['backends'] or not all(
                isinstance(b, dict) and isinstance(b.get('store'), str) and b['store'] for b in data['backends']):
            raise ValueError()
        authorized = scope == 'HOST_LAN_VPN' and trusted == endpoint
        if payload.get('op') == 'health':
            return health
        if payload.get('op') == 'g11' and payload['args'].get('inspect') in ('health', 'probe'):
            health = dict(health, data=dict(data, scope_contract='legacy-trusted' if authorized else 'legacy-blocked'))
        elif not authorized and payload.get('op') == 'g11':
            return dict(status='partial', hits=[], omission='KKM_NOT_IN_SCOPE')
        elif not authorized:
            raise ValueError()
    elif (data.get('scope_contract') != 'kkm.locality/1' or health.get('locality_scope') != scope
          or not isinstance(data.get('branches'), list) or type(data.get('eligible')) is not int
          or data['eligible'] < 0 or not all(isinstance(b, str) for b in data['branches'])):
        raise ValueError()

    def request(op, args, timeout_ms=30000):
        if op == 'health':
            return health
        left = min(timeout_ms, int((deadline-time.monotonic())*1000))
        if left <= 0:
            raise TimeoutError()
        r = exchange(address, scope, revision, op, args, left)
        if not legacy and r['status'] != 'failed' and r.get('locality_scope') != scope:
            raise ValueError()
        return r

    if payload.get('op') == 'evidence':
        return evidence(**payload['args'], timeout_ms=timeout, request=request)
    if payload.get('op') != 'g11':
        return request(**payload)
    args = payload['args']
    if args.get('inspect') == 'probe':
        health['data']['branches'] = probe_branches(health['data'], request)
        return inspect_source('health', args, timeout, request)
    if args.get('inspect') in ('health', 'editions', 'sources', 'read', 'gfs'):
        return inspect_source(args['inspect'], args, timeout, request)
    branch, = args['sources']
    if branch not in BRANCHES or not 1 <= args['limit'] <= 8:
        raise ValueError()
    if not legacy and (branch not in data['branches'] or data['eligible'] == 0):
        return dict(status='partial', hits=[], omission='KKM_NOT_IN_SCOPE')
    result = request('knowledge', args, timeout)
    out = project(result, branch, args['limit'])
    if result['status'] != 'failed':
        parts = states(result['data']['results'][branch])
        stores = {p['store'] for p in parts if 'store' in p}
        if not legacy and (not stores.issubset({'HOST', 'NETWORK', 'K', 'DS', 'G17'}) or (out['hits'] and not stores)):
            raise ValueError()
        out['stores'] = sorted(stores.intersection({'HOST', 'NETWORK', 'K', 'DS', 'G17'}))
        if legacy:
            out['stores'].append('LEGACY')
        if not ipaddress.ip_address(address[1]).is_loopback:
            out['stores'].append('REMOTE_API')
        if scope == 'HOST_ONLY' and any(s != 'HOST' for s in out['stores']):
            raise ValueError()
    return out


if __name__ == '__main__':
    try:
        raw = sys.stdin.buffer.read(65537)
        if len(raw) > 65536:
            raise ValueError()
        result = run(json.loads(raw))
    except TimeoutError:
        result = dict(status='failed', timeout=True)
    except Exception:
        result = dict(status='failed', error='invalid_request_or_transport')
    sys.stdout.buffer.write(json.dumps(result, ensure_ascii=False, allow_nan=False).encode() + b'\n')
    sys.exit({'failed': 1, 'partial': 2, 'complete': 0}[result['status']])
