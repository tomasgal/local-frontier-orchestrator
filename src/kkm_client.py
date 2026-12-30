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
       'search', 'retrieve', 'knowledge', 'wikilookup', 'gfs', 'evidence')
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
                    if branch == 'semantic' and (not (row.get('snippet') or '').strip() or
                                                 row['snippet'].strip() == row['title'].strip()):
                        partial = True
                        continue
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


def article_body(request, loc):
    import base64
    from hashlib import sha256
    r = request('retrieve', dict(locator=loc, scope={'edition_ids':[loc['edition_id']]},
                                 form='raw', max_bytes=1048576))
    if r['status'] == 'failed':
        return r, None
    data = r['data']
    raw = data['raw']
    body = base64.b64decode(raw['base64'], validate=True)
    if (data['locator'] != loc or raw['start'] != 0 or raw['end'] != len(body)
            or sha256(body).hexdigest() != raw['sha256']):
        raise ValueError()
    return r, body if raw['mime'].startswith('text/html') else None


def kiwix_article(result, args, request, need):
    """A fuzzy index match selects a locator. Only a read article can supply evidence."""
    if __package__:
        from .kkm_evidence import passages, terms, matches_need
    else:
        from kkm_evidence import passages, terms, matches_need
    out = project(result, 'kiwix', args['limit'])
    if not out.get('hits'):
        return out
    out['hits'] = []
    branch = result['data']['results']['kiwix']
    rows = branch['response']['data']['items']
    import re
    # Short prefixes of model designations are dropped by terms(). A number
    # alone (e.g. a speed) must not select a different article.
    codes = re.findall(r'(?i)\b[a-z]{1,12}[-\u2010-\u2015]\d+[a-z]*\b', args['q'])
    wanted = terms(args['q'])
    for row in rows[:min(2, args['limit'])]:
        loc = row['locator']
        if loc['edition_id'] == TEST:
            continue
        read, body = article_body(request, loc)
        if not body:
            if read['status'] == 'failed' and failure(read)['timeout']:
                return failure(read)
            out.update(status='partial', omission=out.get('omission') or 'KKM_NO_FULLTEXT')
            continue
        origin = read['data']['provenance']
        if str(origin['revision']) != result['revision'] or not origin['entry_sha256']:
            raise ValueError()
        parts = passages(body, args['q']+' '+need, 4, prose_only=True)
        parts = [p for p in parts if wanted and 2*len(wanted & terms(p['text'])) >= len(wanted)][:min(args['limit'], 2)]
        if codes:
            parts = [p for p in parts if any(re.search(r'(?i)\b' + re.escape(code) + r'\b',
                                                      row['title'] + ' ' + p['text']) for code in codes)]
        if not parts:
            continue
        if len(parts) > 1:
            missing = terms(need or args['q']) - terms(parts[0]['text'])
            if matches_need(need or args['q'], parts[:1]) or not missing.intersection(terms(parts[1]['text'])):
                parts = parts[:1]
        if degraded(read) or read['data']['raw']['truncated'] or origin.get('warnings') or not read.get('coverage_complete', True):
            out.update(status='partial', omission=out.get('omission') or 'KKM_PARTIAL')
        out['stores'] = [s['store'] for s in states(read) if 'store' in s]
        out['details'] = []
        for p in parts:
            address = f"{loc['entry_path']}#p{p['paragraph']}:{p['offset']}"
            out['hits'].append(dict(text=p['text'], attribution='KKM kiwix / '+p['section'],
                                    locator=address, source_id=loc['edition_id'], scope='kkm/kiwix',
                                    revision=read['revision']))
            out['details'].append(dict(locator=loc, origin=origin, title=row['title'], section=p['section'],
                                       paragraph=p['paragraph'], offset=p['offset'], links=p['links']))
        out['covered'] = bool(terms(need) - terms(row['title'])) and matches_need(need, parts)
        if not out['covered']:
            out.update(status='partial', omission=out.get('omission') or 'KKM_PARTIAL')
        return out
    out.update(status='partial', omission=out.get('omission') or 'KKM_CANDIDATE')
    return out


def wiki_read(args, request, native, legacy, confirmed=None):
    """Same kkm.evidence/1 projection on both transports. No locator from the model."""
    if __package__:
        from .kkm_evidence import exact, passages, matches_need, terms
    else:
        from kkm_evidence import exact, passages, matches_need, terms

    title, need = args['q'], args['need']
    title = title.strip().replace('_', ' ')
    if (not title or len(title) > 240 or '://' in title or args.get('topic')
            or not isinstance(need, str) or not need.strip() or len(need) > 240):
        raise ValueError()
    query = dict(q=title, language=args.get('language') or 'eng',
                 max_editions=args.get('max_editions', 5), limit=args['limit'])
    partial = False
    if native:
        r = request('evidence', dict(query, need=need.strip()))
        if r['status'] == 'failed':
            return failure(r)
        data = r['data']
        if data['schema'] != 'kkm.evidence/1':
            raise ValueError()
        stores = {o['store'] for o in data['outcomes']}
        if data.get('state') == 'candidate_pending':
            return dict(status='partial', hits=[], stores=sorted(stores), omission='KKM_CANDIDATE')
        partial = degraded(r) or any(o['state'] != 'ok' for o in data['outcomes'])
    else:
        # Exact spelling only: case-folded titles can identify different articles.
        identity = (title, query['language'], query['max_editions'])
        prior = next((v for v in confirmed or () if tuple(v['key']) == identity), None)
        if prior:
            loc = prior['locator']
            row = dict(title=prior['title'])
            stores = set(prior['stores'])
            partial = prior['partial']
        else:
            r = request('knowledge', dict(query, limit=8, sources=['wikipedia'], interpretation={'mode':'raw'}))
            if r['status'] == 'failed':
                return failure(r)
            if r['data']['schema'] != 'kkm.knowledge/1' or r['data']['requested_sources'] != ['wikipedia']:
                raise ValueError()
            b = r['data']['results']['wikipedia']
            inner = b.get('response', {})
            if b['state'] == 'failed' or inner.get('status') == 'failed':
                return failure(inner or b)
            partial = (degraded(r) or degraded(b) or b['state'] != 'returned'
                       or not inner.get('coverage_complete') or any(o['state'] != 'ok' for o in inner.get('outcomes', [])))
            wiki = inner.get('data', {})
            rows = wiki.get('candidates', [])
            row = exact(rows, title)
            if not row:
                if rows or partial or not inner.get('no_match'):
                    return dict(status='partial', hits=[], omission='KKM_CANDIDATE' if rows else 'KKM_PARTIAL',
                                lookup=['TITLE_AMBIGUOUS' if rows else 'TITLE_UNRESOLVED'])
                return dict(status='complete', hits=[], lookup=['TITLE_NOT_FOUND'])
            loc = row['locator']
            uid = loc['edition_id']
            if uid == TEST or row.get('language', query['language']) != query['language']:
                raise ValueError()
            stores = {o['store'] for o in states(b) if 'store' in o}
            if 'lookup_id' in wiki:
                canonical, = row['canonical']
                confirm = request('wikilookup', dict(action='accept', lookup_id=wiki['lookup_id'], canonical=canonical))
                if confirm['status'] == 'failed':
                    # Legacy aliases can be indexed but unconfirmable. Never read this locator.
                    if legacy and [e.get('code') for e in confirm.get('errors', [])] == ['invalid_request']:
                        return dict(status='partial', hits=[], omission='KKM_CANDIDATE', stores=sorted(stores))
                    return failure(confirm)
                if (confirm['data']['state'] != 'accepted_by_caller' or
                        confirm['data']['accepted']['locator'] != loc):
                    raise ValueError()
                partial |= degraded(confirm)
            elif legacy or wiki.get('state') != 'candidate_pending' or not stores:
                raise ValueError()
        r, body = article_body(request, loc)
        if r['status'] == 'failed':
            return failure(r)
        data = r['data']
        raw = data['raw']
        if body is None:
            raise ValueError()
        partial |= degraded(r) or raw['truncated'] or not r.get('coverage_complete', True)
        stores.update(o['store'] for o in states(r) if 'store' in o)
        data = dict(locator=loc, title=row['title'], provenance=data['provenance'],
                    fragments=passages(body, need, query['limit']))
        partial |= not data['fragments']
    hits = []
    details = []
    if not isinstance(data['fragments'], list) or len(data['fragments']) > query['limit']:
        raise ValueError()
    if data['fragments']:
        loc, origin = data['locator'], data['provenance']
        if (not exact([data], title) or loc['edition_id'] == TEST or origin['origin_uuid'] != loc['edition_id']
                or str(origin['revision']) != r['revision'] or not origin['entry_sha256']):
            raise ValueError()
        if 'store' in origin:
            stores.add(origin['store'])
        partial |= bool(origin.get('warnings'))
        for p in data['fragments']:
            if (not isinstance(p['text'], str) or not p['text'].strip() or len(p['text']) > 680
                    or type(p['paragraph']) != int or p['paragraph'] < 1
                    or type(p['offset']) != int or p['offset'] < 0
                    or not isinstance(p['links'], list) or len(p['links']) > 9
                    or not all(isinstance(s, str) and len(s) <= 100 for s in p['links'])):
                raise ValueError()
            address = f"{loc['entry_path']}#p{p['paragraph']}:{p['offset']}"
            hits.append(dict(text=p['text'], attribution='KKM wikipedia / '+p['section'],
                             locator=address, source_id=loc['edition_id'], scope='kkm/wikipedia', revision=r['revision']))
            details.append(dict(locator=loc, origin=origin, title=data['title'], section=p['section'],
                                paragraph=p['paragraph'], offset=p['offset'], links=p['links']))
    if hits and not native and confirmed is not None and not prior and len(confirmed) < 10:
        confirmed.append(dict(key=identity, locator=loc, title=row['title'],
                              stores=sorted(stores), partial=partial))
    covered = bool(terms(need) - terms(title)) and matches_need(need, data['fragments'])
    return dict(status='partial' if partial else 'complete', hits=hits, details=details, covered=covered,
                lookup=[] if hits else ['PASSAGE_NOT_FOUND' if not native or data.get('locator') else 'UNRESOLVED'],
                stores=sorted(stores), omission='KKM_PARTIAL' if partial else None)


def wiki_plan(args, request, native, legacy, confirmed=None):
    clauses = list(dict.fromkeys(q.strip().replace('_',' ') for q in args['q'].split(';;')))
    if len(clauses) == 1:
        return wiki_read(dict(args, q=clauses[0]), request, native, legacy, confirmed)
    if len(clauses) != 2 or args['limit'] < 2:
        raise ValueError()
    # The request closure enforces one shared deadline across both reads.
    results = []
    for i, q in enumerate(clauses):
        try:
            results.append(wiki_read(dict(args, q=q, limit=(args['limit']+i)//2), request, native, legacy, confirmed))
        except (ValueError, KeyError, TypeError, OSError, http.client.HTTPException) as exc:
            results.append(dict(status='failed', timeout=isinstance(exc, TimeoutError)))
    if all(r['status']=='failed' for r in results):
        return dict(status='failed', timeout=any(r.get('timeout') for r in results))
    partial = any(r['status']!='complete' or not r['hits'] for r in results)
    return dict(status='partial' if partial else 'complete', omission='KKM_PARTIAL' if partial else None,
                lookup=[code for r in results for code in (['PROVIDER_FAILURE'] if r['status']=='failed' else r.get('lookup', []))],
                covered=all(r.get('covered') for r in results),
                hits=[h for r in results for h in r.get('hits', [])],
                details=[d for r in results for d in r.get('details', [])],
                stores=sorted({s for r in results for s in r.get('stores', [])}))


def run(payload):
    payload = payload.copy()
    scope = payload.pop('scope')
    endpoint = payload.pop('endpoint')
    trusted = payload.pop('trusted_legacy_endpoint', None)
    address = target(endpoint, scope)
    timeout = payload.get('timeout_ms', 30000)
    deadline = time.monotonic() + timeout / 1000
    # Reuse only the revision of an explicitly trusted legacy deployment within this turn.
    # Locality-aware services always recheck eligibility before sending search terms.
    confirmed = []
    cached = payload.pop('legacy_health', None)
    if (cached and scope == 'HOST_LAN_VPN' and trusted == endpoint == cached['endpoint']
            and payload.get('op') == 'g11' and not payload['args'].get('inspect')):
        health = cached['health']
        confirmed = list(cached.get('confirmed', []))
        if 'scope_contract' in health['data'] or 'locality_scope' in health:
            raise ValueError()
    else:
        try:
            health = exchange(address, scope, None, 'health', {}, min(timeout, 2000))
        except OSError as exc:
            # A shortened turn deadline cannot establish endpoint availability.
            if isinstance(exc, TimeoutError) and timeout < 2000:
                raise
            return dict(status='failed', error='endpoint_unavailable')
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
    if branch == 'wikipedia' and args.get('evidence'):
        out = wiki_plan(args, request, data.get('evidence') == 'kkm.evidence/1', legacy,
                        confirmed if legacy else None)
        stores = set(out.get('stores', []))
    else:
        result = request('knowledge', args, timeout)
        article = branch == 'kiwix' and payload.get('article') is True
        out = kiwix_article(result, args, request, payload.get('need', '')) if article else project(result, branch, args['limit'])
        # Index terms alone only establish relevance. Leave coverage to adaptive planning.
        if result['status'] != 'failed':
            parts = states(result['data']['results'][branch])
            stores = {p['store'] for p in parts if 'store' in p} | set(out.get('stores', []))
    if out['status'] != 'failed':
        if not legacy and (not stores.issubset({'HOST', 'NETWORK', 'K', 'DS', 'G17'}) or (out['hits'] and not stores)):
            raise ValueError()
        out['stores'] = sorted(stores.intersection({'HOST', 'NETWORK', 'K', 'DS', 'G17'}))
        if legacy:
            out['stores'].append('LEGACY')
            if args.get('sources'):
                out['legacy_health'] = dict(endpoint=endpoint, health=dict(status=health['status'], revision=revision,
                    data=dict(service=data['service'], catalog=data['catalog'], snapshot_revision=data['snapshot_revision'],
                              backends=[dict(store=b['store']) for b in data['backends']])))
            if confirmed:
                out['legacy_health']['confirmed'] = confirmed
        if not ipaddress.ip_address(address[1]).is_loopback:
            out['stores'].append('REMOTE_API')
        if scope == 'HOST_ONLY' and any(s != 'HOST' for s in out['stores']):
            raise ValueError()
    return out


if __name__ == '__main__':
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    try:
        raw = sys.stdin.buffer.read(65537)
        if len(raw) > 65536:
            raise ValueError()
        result = run(json.loads(raw))
    except ConnectionRefusedError:
        result = dict(status='failed', error='endpoint_unavailable')
    except TimeoutError:
        result = dict(status='failed', timeout=True)
    except Exception:
        result = dict(status='failed', error='invalid_request_or_transport')
    sys.stdout.buffer.write(json.dumps(result, ensure_ascii=False, allow_nan=False).encode() + b'\n')
    sys.exit({'failed': 1, 'partial': 2, 'complete': 0}[result['status']])
