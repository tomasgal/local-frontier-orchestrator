"""Consolidated offline checks, plus opt-in MS1 snapshot and live replay."""
import base64
import hashlib
import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'src'))
from functools import partial
from unittest.mock import patch
from kkm_client import run, probe_branches
from kkm_client import exchange, project, evidence, TEST

# Historical G26 replay only. This fixture targets the accepted revision explicitly.
request = partial(exchange, ('http', '127.0.0.1', 8097), 'HOST_LAN_VPN', '3', timeout_ms=30000)


def offline():
    def forbidden(*args):
        raise AssertionError('Unexpected branch query')
    assert probe_branches(dict(scope_contract='legacy-blocked', branches=['kiwix']), forbidden) == []
    assert probe_branches(dict(scope_contract='kkm.locality/1', eligible=0, branches=['kiwix']), forbidden) == []
    assert probe_branches(dict(scope_contract='kkm.locality/1', eligible=1,
                               branches=['kiwix', 'unknown']), forbidden) == ['kiwix']
    def probe(op, args):
        assert op == 'knowledge' and args['q'] == 'Aristotle' and args['limit'] == 1
        results = dict(wikipedia=dict(state='returned', response=dict(coverage_complete=False, data={})),
                       semantic=dict(state='returned', response=dict(data={}, outcomes=[dict(state='unavailable')])),
                       kiwix=dict(state='skipped'), bibliotheca=dict(state='failed'),
                       calibre=dict(state='returned', data={}, errors=[dict(code='forbidden')]))
        return dict(status='partial', data=dict(schema='kkm.knowledge/1', results=results))
    assert probe_branches(dict(scope_contract='legacy-trusted'), probe) == ['wikipedia']
    origin = 'http://127.0.0.1:8097'
    data = dict(service='KKM', catalog='ok', snapshot_revision='3', backends=[dict(store='archive')])
    health = dict(status='complete', revision='3', data=data, truncated=False)
    for scope, trust in [('HOST_ONLY', origin), ('HOST_LAN_VPN', ''), ('HOST_LAN_VPN', origin+'0')]:
        for args in [dict(sources=['kiwix'], q='private', limit=1), dict(inspect='read'), dict(inspect='gfs'),
                     dict(sources=['wikipedia'], q='private', need='geography', evidence=True, limit=1)]:
            with patch('kkm_client.exchange', return_value=health) as wire:
                blocked = run(dict(endpoint=origin, scope=scope, trusted_legacy_endpoint=trust,
                                   op='g11', args=args))
                assert blocked['omission'] == 'KKM_NOT_IN_SCOPE' and not blocked['hits']
                assert wire.call_count == 1 and wire.call_args.args[3:5] == ('health', {})
    for bad in [dict(health, locality_scope='HOST_ONLY'), dict(health, data=dict(data, scope_contract='unknown')),
                dict(health, data=dict(data, backends=[])), dict(health, data=dict(data, snapshot_revision='2'))]:
        with patch('kkm_client.exchange', return_value=bad) as wire:
            try:
                run(dict(endpoint=origin, scope='HOST_LAN_VPN', trusted_legacy_endpoint=origin,
                         op='g11', args=dict(sources=['kiwix'], q='private', limit=1)))
            except ValueError:
                assert wire.call_count == 1
            else:
                raise AssertionError('Invalid capability downgrade')
    inner = dict(status='complete', coverage_complete=True, no_match=True,
                 outcomes=[], data={'items': []})
    b = dict(state='returned', response=inner)
    r = dict(status='complete', revision='3', data=dict(schema='kkm.knowledge/1',
             requested_sources=['semantic'], results={'semantic': b}))
    assert project(r, 'semantic', 1)['status'] == 'complete'
    lookup = dict(endpoint=origin, scope='HOST_LAN_VPN', trusted_legacy_endpoint=origin,
                   op='g11', args=dict(sources=['semantic'], q='test', limit=1))
    with patch('kkm_client.exchange', side_effect=[health, r, r]) as wire:
        cache = run(lookup.copy())['legacy_health']
        run(dict(lookup, legacy_health=cache))
        assert [(c.args[2], c.args[3]) for c in wire.call_args_list] == [
            (None, 'health'), ('3', 'knowledge'), ('3', 'knowledge')]
    for change in (dict(scope='HOST_ONLY'), dict(trusted_legacy_endpoint=''), dict(endpoint=origin[:-1]+'8')):
        with patch('kkm_client.exchange', return_value=health) as wire:
            assert run(dict(lookup, legacy_health=cache, **change))['omission'] == 'KKM_NOT_IN_SCOPE'
            assert wire.call_count == 1 and wire.call_args.args[3] == 'health'
    inner['outcomes'] = [dict(state='no_fulltext')]
    p = project(r, 'semantic', 1)
    assert p['status'] == 'partial' and p['omission'] == 'KKM_NO_FULLTEXT'
    inner['outcomes'] = []
    inner['data']['stages'] = [{'attempts': [{'errors': [{'code': 'no_fulltext'}]}]}]
    assert project(r, 'semantic', 1)['omission'] == 'KKM_NO_FULLTEXT'
    del inner['data']['stages']
    inner['status'] = 'partial'
    assert project(r, 'semantic', 1)['status'] == 'partial'
    inner.update(status='failed', errors=[{'code': 'timeout'}])
    assert project(r, 'semantic', 1)['timeout']
    inner.update(status='complete', errors=[], no_match=False)
    loc = dict(edition_id=TEST, entry_path='entry')
    inner['data']['items'] = [dict(title='x', snippet='a'*1021 + '🌍', locator=loc)]
    assert not project(r, 'semantic', 1)['hits']
    loc['edition_id'] = 'real'
    row = inner['data']['items'][0]
    with patch.dict(row, snippet=''):
        assert not project(r, 'semantic', 1)['hits']
    row.update(origin_group='same', origins=[dict(origin_uuid='original', origin_path='book.pdf', page=2)])
    inner['data']['items'].append(dict(row, locator=dict(edition_id='second', entry_path='copy')))
    p = project(r, 'semantic', 2)
    assert len(p['hits']) == 1 and p['hits'][0]['locator'] == 'book.pdf#page=2'
    p = project(r, 'semantic', 1)
    assert p['status'] == 'partial' and 'truncated' in p['hits'][0]['attribution']
    for op in ('cancel', '../health', 'http://example.invalid'):
        try:
            request(op, {})
        except ValueError:
            continue
        raise AssertionError(op)


def pages(op):
    args = {'limit': 100}
    while True:
        r = request(op, args)
        assert r['status'] == 'complete'
        yield from r['data']['items']
        if not r['next_cursor']:
            break
        args = {'cursor': r['next_cursor']}


def inventory(snapshot, library):
    raw = Path(snapshot).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == '850c05422400bad01d8de8533d7c84a120d54cc94120d41667ca5df9e29403e5'
    tables = json.loads(raw)['payload']['tables']
    editions = list(pages('editions'))
    locations = list(pages('locations'))
    assert {e['edition_id'] for e in editions} == {e[0] for e in tables['edition']}
    assert {(c['copy_id'], c['store'], c['representation_id']) for c in locations} == {
        tuple(c[:3]) for c in tables['copy']}
    path = Path(library)
    files = {f.name: f.stat().st_size for f in path.glob('*.zim')}
    registered = {Path(b.get('path')).name for b in ET.parse(path/'library.xml').iter('book')}
    assert files == {c[3]: json.loads(c[4])['stat'][0] for c in tables['copy'] if c[1] == 'K'}
    print('editions', len(editions), 'locations', len(locations), 'registered', len(registered),
          'unregistered', len(files.keys()-registered), 'parts', len(list(path.glob('*.part*'))))
    assert registered == files.keys()
    assert all(c['availability'] == 'live' for c in locations)


def passages_and_links():
    from kkm_evidence import exact, passages, matches_need
    from kkm_client import wiki_plan, kiwix_article
    from threading import Barrier
    article = b"""<p>Some unrelated article text with a <a href="Sun">star</a>.</p>
        <h2>Orbital period</h2><p>The orbital period is 687 days, not one year.</p>
        <p>The orbital period is 687 days, not one year.</p>
        <a href="https://example.invalid/leak">web</a><a href="../escape">path</a>
        <script>orbital period secret</script>"""
    parts = passages(article, 'orbital period', 3)
    assert len(parts) == 1 and parts[0]['section'] == 'Orbital period'
    assert parts[0]['text'] == 'The orbital period is 687 days, not one year.'
    assert parts[0]['links'] == ['Sun'] and matches_need('orbital period', parts)
    assert not matches_need('orbital period and diameter', parts)
    assert exact([dict(title='Mercury (planet)')], 'Mercury') is None
    assert exact([dict(title='Mars'), dict(title='Mars')], 'Mars') is None
    args = dict(q='Mars', need='orbital period', limit=2)
    loc = dict(edition_id='edition', entry_path='Mars', source_id='source', representation_id='zim:edition')
    row = dict(locator=loc, title='Mars', canonical=['https://en.wikipedia.org/wiki/Mars'])
    index = dict(status='complete', revision='3', data=dict(schema='kkm.knowledge/1',
                 requested_sources=['kiwix'], results=dict(kiwix=dict(state='returned',
                 response=dict(status='complete', coverage_complete=True, data=dict(items=[row]))))))
    def read(op, fields):
        assert op == 'retrieve' and fields['locator'] == loc and fields['scope'] == {'edition_ids':['edition']}
        return dict(status='complete', revision='3', data=dict(locator=loc,
                    provenance=dict(revision='3', entry_sha256=hashlib.sha256(body).hexdigest()),
                    raw=dict(start=0, end=len(body), truncated=False, mime='text/html',
                             base64=base64.b64encode(body).decode(), sha256=hashlib.sha256(body).hexdigest())))
    body = b'<title>Mars</title><h2>Mars</h2><table><tr><td>Mars metadata</td></tr></table>'
    assert not kiwix_article(index, args, read, 'orbit')['hits']
    body += b'<p>Mars has an orbital period of about 687 days.</p>'
    fallback = kiwix_article(index, dict(args,q='Mars planet'), read, 'orbital period')
    assert fallback['covered'] and fallback['hits'][0]['text'] == 'Mars has an orbital period of about 687 days.'
    assert fallback['details'][0]['locator'] == loc
    body += b'<p>Mars merchandise is on sale at the souvenir store.</p>'
    partial = kiwix_article(index, args, read, 'diameter')
    assert partial['status'] == 'partial' and len(partial['hits']) == 1
    assert '687' in partial['hits'][0]['text']
    def wire(op, fields):
        if op == 'knowledge':
            assert fields['q'] == 'Mars' and fields['language'] == 'eng'
            inner = dict(status='complete', coverage_complete=True, data=dict(candidates=[row], lookup_id='ref'))
            return dict(status='complete', data=dict(schema='kkm.knowledge/1', requested_sources=['wikipedia'],
                        results=dict(wikipedia=dict(state='returned', response=inner))))
        assert op == 'wikilookup'
        return dict(status='complete', data=dict(state='accepted_by_caller',
                    accepted=dict(locator=dict(loc, entry_path='Other'))))
    try:
        wiki_plan(args, wire, False, True)
    except ValueError:
        pass
    else:
        raise AssertionError('Mismatched confirmation admitted')
    def rejected(op, fields):
        if op == 'knowledge':
            return wire(op, fields)
        assert op == 'wikilookup'
        return dict(status='failed', errors=[dict(code='invalid_request')])
    alias = wiki_plan(args, rejected, False, True)
    assert alias['status'] == 'partial' and not alias['hits'] and alias['omission'] == 'KKM_CANDIDATE'
    assert wiki_plan(args, rejected, False, False)['status'] == 'failed'
    barrier = Barrier(2, timeout=5)
    def pair(op, fields):
        assert op == 'evidence' and fields['limit'] == 1
        barrier.wait()
        if fields['q'] == 'Sun':
            raise TimeoutError()
        return dict(status='complete', revision='3', data=dict(schema='kkm.evidence/1', locator=loc,
                    outcomes=[dict(store='HOST', state='ok')], title='Mars', fragments=parts,
                    provenance=dict(origin_uuid='edition', revision='3', entry_sha256=hashlib.sha256(article).hexdigest())))
    both = wiki_plan(dict(args, q='Mars ;; Sun'), pair, True, False)
    assert len(both['hits']) == 1 and both['status'] == 'partial' and not both['covered']
    assert both['hits'][0]['text'] == parts[0]['text']
    print('PASS extraction, links, exact confirmation, concurrent timeout and surviving fragment')


def replay():
    r = request('knowledge', dict(q='Aristotle', language='eng', sources=['wikipedia']))
    wiki = r['data']['results']['wikipedia']['response']['data']
    candidate = wiki['candidates'][0]
    accepted = request('wikilookup', dict(action='accept', lookup_id=wiki['lookup_id'],
                                          canonical=candidate['canonical'][0]))
    assert accepted['data']['state'] == 'accepted_by_caller'
    loc = accepted['data']['accepted']['locator']
    a, b = (evidence(loc, request=lambda op, args, ms: request(op, args, timeout_ms=ms)) for _ in range(2))
    d = a['retrieval']['data']
    assert d['locator'] == loc and d['provenance']['origin_uuid'] == loc['edition_id']
    assert d['provenance']['entry_sha256'] == b['retrieval']['data']['provenance']['entry_sha256']
    assert d['derived'] == b['retrieval']['data']['derived']
    assert d['raw']['truncated'] and d['derived']['truncated']
    assert b'<' in base64.b64decode(d['raw']['base64'])
    text = d['derived']['text']
    assert 'Aristotle' in text and 'Stagira' in text and '<html' not in text and 'Ἀ' in text
    assert a['metadata']['data']['items'][0]['date'] and a['license']
    print('accepted locator, raw/derived Unicode, truncation and replay PASS')


if __name__ == '__main__':
    offline()
    passages_and_links()
    print('offline projection PASS')
    if len(sys.argv) > 1:
        inventory(*sys.argv[1:])
        replay()
