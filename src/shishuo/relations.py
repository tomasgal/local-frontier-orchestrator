"""Bounded directional relation retrieval from a version-pinned Shishuo corpus.

Selectors discover actual labels, not semantic equivalence. All returned claims
are model extractions; the original predicate and qualifications are retained.
"""
import re
import time
from read_only import ShishuoReader, ShishuoUnavailable

_LABEL = re.compile(r'[a-z][a-z0-9_]{0,63}')
_FIELD = 'data.baseline.claim.claim.predicate'
_FILTER = "FROM kg_node WHERE kind = 'corpus_claim' AND data.baseline.claim.kind = 'relations' "
# Group by the projected field; bound the inventory independently of the result limit.
_INVENTORY = ('SELECT ' + _FIELD + ' AS predicate ' + _FILTER
              + 'GROUP BY predicate ORDER BY predicate LIMIT 129;')
_PREFIX = ('SELECT graph_id, data.baseline AS baseline, data.repair_candidate_id AS repair_candidate_id '
           + _FILTER + 'AND ' + _FIELD + ' IN $predicates AND ')
_QUERIES = {
    'incoming': _PREFIX + 'data.baseline.claim.claim.object = $person ORDER BY graph_id LIMIT 9;',
    'outgoing': _PREFIX + 'data.baseline.claim.claim.subject = $person ORDER BY graph_id LIMIT 9;'
}


def _selectors(value):
    # Comma-separated exact labels or trailing-prefix selectors, compatible with
    # the existing scalar-only operation argument contract. No SQL or regex syntax.
    if not isinstance(value, str) or not 1 <= len(value) <= 512:
        raise ValueError('Invalid predicate selector.')
    parts = value.split(',')
    if not 1 <= len(parts) <= 8 or len(set(parts)) != len(parts):
        raise ValueError('Expected 1..8 distinct predicate selectors.')
    for p in parts:
        if p.endswith('*'):
            if len(p) < 3 or not _LABEL.fullmatch(p[:-1]):
                raise ValueError('Expected a prefix of at least two characters.')
        elif not _LABEL.fullmatch(p):
            raise ValueError('Invalid exact predicate selector.')
    return parts


def _claim(row, person, direction, predicates):
    try:
        baseline = row['baseline']
        record = baseline['claim']
        claim = record['claim']
        audit = baseline['decision']
        story = baseline['story_id']
        local_id = record['id']
        graph_id = row['graph_id']
        if (record['kind'] != 'relations' or claim['predicate'] not in predicates
                or claim['object' if direction == 'incoming' else 'subject'] != person
                or not isinstance(story, str) or not re.fullmatch(r'[1-9][0-9]*\.[1-9][0-9]*', story)
                or not isinstance(local_id, str) or not re.fullmatch(r'r[0-9]{3,}', local_id)):
            raise ValueError()
        ch, n = map(int, story.split('.'))
        if (not isinstance(graph_id, str) or not graph_id.startswith(f'claim:shishuo-{ch:02d}-{n:03d}-')
                or len(graph_id) > 256):
            raise ValueError()
        for field in ('subject', 'object', 'polarity', 'modality', 'description_sk'):
            if not isinstance(claim[field], str) or not claim[field].strip():
                raise ValueError()
        if audit['verdict'] not in ('supported', 'unsupported', 'contradicted', 'ambiguous'):
            raise ValueError()
    except (ValueError, TypeError, KeyError):
        raise ShishuoUnavailable('Invalid or mismatched directional claim.') from None
    return {'direction': direction, 'role': 'MODEL_CLAIM', 'graph_id': graph_id,
            'story_id': story, 'claim_id': local_id, 'extraction': claim,
            'model_audit': audit, 'repair_candidate_id': row.get('repair_candidate_id')}


def _deadline(expected_fingerprint, timeout_ms):
    if not isinstance(expected_fingerprint, str) or not re.fullmatch(r'[0-9a-f]{64}', expected_fingerprint):
        raise ValueError('Expected a pinned corpus fingerprint.')
    if type(timeout_ms) is not int or not 1 <= timeout_ms <= 2500:
        raise ValueError('Invalid timeout.')
    return time.monotonic() + timeout_ms / 1000.0


class ShishuoRelationsReader(ShishuoReader):
    def _inventory(self, deadline):
        rows = self._read_rows(_INVENTORY, {}, deadline)
        # Fail closed rather than pretending a truncated vocabulary is complete.
        if len(rows) > 128:
            raise ShishuoUnavailable('Predicate inventory exceeds bound.')
        labels = []
        for row in rows:
            label = row.get('predicate')
            if not isinstance(label, str) or not _LABEL.fullmatch(label) or label in labels:
                raise ShishuoUnavailable('Invalid predicate inventory.')
            labels.append(label)
        return sorted(labels)

    def list_predicates(self, expected_fingerprint, timeout_ms=1500):
        deadline = _deadline(expected_fingerprint, timeout_ms)
        self._check_marker(expected_fingerprint, deadline)
        labels = self._inventory(deadline)
        if time.monotonic() >= deadline:
            raise TimeoutError('Shishuo predicate inventory timed out.')
        return {'fingerprint': expected_fingerprint, 'predicates': labels}

    def find_relations(self, expected_fingerprint, person, predicate_selector, direction,
                       limit=4, timeout_ms=1500):
        """Up to limit claims per side. Prefix matches are candidates, not synonyms.

        Inventory and both directional queries share the same deadline. A selector
        with no matching predicate is distinguished from a valid empty relation search.
        """
        deadline = _deadline(expected_fingerprint, timeout_ms)
        selectors = _selectors(predicate_selector)
        if (not isinstance(person, str) or not person.strip() or len(person) > 128
                or direction not in ('incoming', 'outgoing', 'both')
                or type(limit) is not int or not 1 <= limit <= 8):
            raise ValueError('Invalid relation arguments.')
        self._check_marker(expected_fingerprint, deadline)
        inventory = self._inventory(deadline)
        matched = {s: [p for p in inventory if (p.startswith(s[:-1]) if s.endswith('*') else p == s)]
                   for s in selectors}
        missing = [s for s, labels in matched.items() if not labels]
        predicates = sorted({p for labels in matched.values() for p in labels})
        # No partial predicate expansion; ask for narrower selectors instead.
        if len(predicates) > 16:
            raise ValueError('Predicate expansion exceeds 16 labels; narrow the selector.')
        sides = ('incoming', 'outgoing') if direction == 'both' else (direction,)
        groups = {side: {'claims': [], 'partial': False} for side in sides}
        for side in sides if predicates else ():
            rows = self._read_rows(_QUERIES[side], {'person': person, 'predicates': predicates}, deadline)
            if len(rows) > 9:
                raise ShishuoUnavailable('Relation query exceeded fixed row bound.')
            claims = [_claim(row, person, side, predicates) for row in rows]
            if len({c['graph_id'] for c in claims}) != len(claims):
                raise ShishuoUnavailable('Duplicate directional claim identity.')
            groups[side] = {'claims': claims[:limit], 'partial': len(claims) > limit}
        if time.monotonic() >= deadline:
            raise TimeoutError('Shishuo relations timed out.')
        status = ('NO_PREDICATES' if not predicates else
                  'PARTIAL' if missing or any(g['partial'] for g in groups.values()) else
                  'OK' if any(g['claims'] for g in groups.values()) else 'NO_MATCHES')
        return {'status': status, 'fingerprint': expected_fingerprint, 'person': person,
                'selector': predicate_selector, 'matched_predicates': predicates,
                'unmatched_selectors': missing, 'groups': groups}
