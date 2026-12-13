"""Read exact source paragraphs via the accepted native story adjacency.

Record IDs in SELECT statements are constructed from a hashed story ID or
validated returned record IDs, never interpolated model-controlled SQL.
"""
import hashlib
import re
import time
from relations import ShishuoRelationsReader, _deadline
from read_only import ShishuoUnavailable

_STORY = re.compile(r'[1-9][0-9]{0,2}\.[1-9][0-9]{0,3}')
_PARAGRAPH = re.compile(r'P[1-9][0-9]{0,3}')
_EDGE = re.compile(r'kg_edge:h[0-9a-f]{64}')
_NODE = re.compile(r'kg_node:h[0-9a-f]{64}')


def _rid(graph_id):
    return 'kg_node:h' + hashlib.sha256(graph_id.encode('utf-8')).hexdigest()


def _checked_ids(ids, pattern, bound=128):
    if (not isinstance(ids, list) or len(ids) > bound or
            any(not isinstance(i, str) or not pattern.fullmatch(i) for i in ids) or
            len(set(ids)) != len(ids)):
        raise ShishuoUnavailable('Invalid or oversized evidence adjacency.')
    return ids


class ShishuoEvidenceReader(ShishuoRelationsReader):
    def get_evidence(self, fingerprint, story, paragraphs, limit=4, timeout_ms=1500):
        deadline = _deadline(fingerprint, timeout_ms)
        if (not isinstance(story, str) or not _STORY.fullmatch(story) or
                not isinstance(paragraphs, str) or type(limit) is not int or not 1 <= limit <= 8):
            raise ValueError('Invalid source locator arguments.')
        wanted = [] if paragraphs == 'all' else paragraphs.split(',')
        if paragraphs != 'all' and (not 1 <= len(wanted) <= 8 or
                any(not _PARAGRAPH.fullmatch(p) for p in wanted) or len(set(wanted)) != len(wanted)):
            raise ValueError('Invalid paragraph selector.')
        self._check_marker(fingerprint, deadline)
        story_id = 'story:' + story
        root = _rid(story_id)
        rows = self._read_rows('SELECT graph_id,data FROM ' + root + ';', {}, deadline)
        if not rows:
            return {'status': 'NO_MATCHES', 'fingerprint': fingerprint, 'story': story, 'paragraphs': []}
        if len(rows) != 1 or rows[0].get('graph_id') != story_id:
            raise ShishuoUnavailable('Invalid evidence story identity.')
        # Same SELECT VALUE traversal used by the accepted v6.2b CLI.
        links = self._read_result('SELECT VALUE ->kg_edge FROM ' + root + ';', {}, deadline)
        if len(links) != 1:
            raise ShishuoUnavailable('Invalid or oversized evidence adjacency.')
        edge_ids = _checked_ids(links[0], _EDGE)
        edges = []
        for start in range(0, len(edge_ids), 32):
            edges += self._read_rows('SELECT role,out FROM ' + ','.join(edge_ids[start:start+32]) + ';', {}, deadline)
        if len(edges) != len(edge_ids) or any(not isinstance(e.get('role'), str) for e in edges):
            raise ShishuoUnavailable('Invalid or oversized evidence adjacency.')
        ids = _checked_ids([e.get('out') for e in edges if e['role'] == 'contains_evidence'], _NODE)
        if not ids:
            raise ShishuoUnavailable('Invalid or oversized evidence adjacency.')
        # Metadata first; do not read unrequested passage bodies.
        meta = []
        for start in range(0, len(ids), 32):
            meta += self._read_rows('SELECT graph_id,data.id AS paragraph,data.basis AS basis FROM ' + ','.join(ids[start:start+32]) + ';', {}, deadline)
        try:
            if len(meta) != len(ids):
                raise ValueError()
            by_paragraph = {}
            for m in meta:
                paragraph, graph_id, basis = m['paragraph'], m['graph_id'], m['basis']
                if (not isinstance(paragraph, str) or not _PARAGRAPH.fullmatch(paragraph) or
                        paragraph in by_paragraph or not isinstance(graph_id, str) or len(graph_id) > 256 or
                        _rid(graph_id) not in ids or not isinstance(basis, str) or not basis.strip() or len(basis) > 80):
                    raise ValueError()
                by_paragraph[paragraph] = m
            if len({_rid(m['graph_id']) for m in meta}) != len(ids):
                raise ValueError()
        except (KeyError, TypeError, ValueError):
            raise ShishuoUnavailable('Invalid evidence paragraph identity.') from None
        selected = sorted((p for p in by_paragraph if not wanted or p in wanted), key=lambda p: int(p[1:]))
        partial = (bool(wanted) and bool(selected) and len(selected) != len(wanted)) or len(selected) > limit
        passages = []
        for paragraph in selected[:limit]:
            m = by_paragraph[paragraph]
            rows = self._read_rows('SELECT graph_id,data FROM ' + _rid(m['graph_id']) + ';', {}, deadline)
            try:
                if len(rows) != 1 or rows[0]['graph_id'] != m['graph_id']:
                    raise ValueError()
                data = rows[0]['data']
                if data['id'] != paragraph or data['basis'] != m['basis'] or not isinstance(data['text'], str) or not data['text'].strip():
                    raise ValueError()
                passages.append({'graph_id': m['graph_id'], 'paragraph': paragraph, 'basis': m['basis'], 'text': data['text']})
            except (KeyError, TypeError, ValueError):
                raise ShishuoUnavailable('Invalid evidence paragraph identity.') from None
        if time.monotonic() >= deadline:
            raise TimeoutError('Shishuo evidence timed out.')
        return {'status': 'PARTIAL' if partial else 'OK' if passages else 'NO_MATCHES',
                'fingerprint': fingerprint, 'story': story, 'paragraphs': passages}
