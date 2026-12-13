"""Synthetic and optional live read-only acceptance of general relation retrieval."""
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'src' / 'shishuo'))
from relations import ShishuoRelationsReader, ShishuoUnavailable, _QUERIES, _INVENTORY

FP = 'a' * 64
PERSON = 'Synthetic Person'


def row(side, n=1, polarity='affirmed', modality='reported', verdict='supported',
        person=PERSON, predicate='visited'):
    return {'graph_id': f'claim:shishuo-01-{n:03d}-r001', 'repair_candidate_id': 'candidate',
            'baseline': {'story_id': f'1.{n}', 'claim': {'id': 'r001', 'kind': 'relations', 'claim': {
                'subject': 'Other Person' if side == 'incoming' else person,
                'object': person if side == 'incoming' else 'Other Person',
                'predicate': predicate, 'polarity': polarity, 'modality': modality,
                'description_sk': 'Synthetic proposition', 'evidence_ids': ['P1']}},
                'decision': {'verdict': verdict, 'reason_sk': 'Synthetic audit'}}}


class RelationsTests(unittest.TestCase):
    def setUp(self):
        self.reader = ShishuoRelationsReader('http://127.0.0.1:18080', 'lfo_shishuo_ro', 'synthetic')
        # Only visited/spoke_to are observed labels; other examples are deliberately synthetic.
        self.labels = ['visited', 'visit_requested', 'spoke_to']
        self.incoming = [row('incoming', n) for n in range(1, 4)]
        self.outgoing = [row('outgoing', 4, 'negated', 'intended', 'contradicted', predicate='visit_requested')]
        self.calls = []

    def transport(self, sql, variables, deadline):
        self.calls.append((sql, variables, deadline))
        if 'kg_import:v58' in sql:
            return [{'fingerprint': FP, 'status': 'complete'}]
        if sql == _INVENTORY:
            return [{'predicate': p} for p in self.labels]
        data = self.incoming if sql == _QUERIES['incoming'] else self.outgoing
        return [r for r in data if r['baseline']['claim']['claim']['predicate'] in variables['predicates']]

    def search(self, selector='visit*', direction='both', limit=4, person=PERSON):
        with patch.object(self.reader, '_read_rows', side_effect=self.transport):
            return self.reader.find_relations(FP, person, selector, direction, limit)

    def test_inventory(self):
        with patch.object(self.reader, '_read_rows', side_effect=self.transport):
            self.assertEqual(self.reader.list_predicates(FP)['predicates'], sorted(self.labels))
        self.assertEqual(len(self.calls), 2)

    def test_prefix_both_directions_and_partial(self):
        result = self.search(limit=2)
        self.assertEqual(result['status'], 'PARTIAL')
        self.assertEqual(result['matched_predicates'], ['visit_requested', 'visited'])
        self.assertEqual(len(result['groups']['incoming']['claims']), 2)
        c = result['groups']['outgoing']['claims'][0]
        self.assertEqual(c['role'], 'MODEL_CLAIM')
        self.assertEqual(c['extraction']['predicate'], 'visit_requested')
        self.assertEqual(c['extraction']['polarity'], 'negated')
        self.assertEqual(c['extraction']['modality'], 'intended')
        self.assertEqual(c['model_audit']['verdict'], 'contradicted')
        self.assertEqual(c['repair_candidate_id'], 'candidate')
        self.assertEqual(len({x[2] for x in self.calls}), 1)

    def test_exact_and_bound_person(self):
        person = "Synthetic'; SELECT * FROM kg_node; --"
        self.incoming = [row('incoming', person=person)]
        result = self.search('visited', 'incoming', person=person)
        self.assertEqual(result['matched_predicates'], ['visited'])
        self.assertEqual(list(result['groups']), ['incoming'])
        self.assertEqual(self.calls[2][1], {'person': person, 'predicates': ['visited']})
        self.assertNotIn(person, self.calls[2][0])

    def test_other_relation_and_multiple_selectors(self):
        self.incoming = [row('incoming', predicate='spoke_to')]
        result = self.search('visited,spoke_to', 'incoming')
        self.assertEqual(result['matched_predicates'], ['spoke_to', 'visited'])
        self.assertEqual(result['groups']['incoming']['claims'][0]['extraction']['predicate'], 'spoke_to')

    def test_unknown_predicate_distinct_from_no_matches(self):
        result = self.search('unknown')
        self.assertEqual(result['status'], 'NO_PREDICATES')
        self.assertEqual(len(self.calls), 2)
        self.incoming = []; self.outgoing = []
        self.assertEqual(self.search('visited')['status'], 'NO_MATCHES')
        result = self.search('visited,unknown')
        self.assertEqual(result['status'], 'PARTIAL')
        self.assertEqual(result['unmatched_selectors'], ['unknown'])

    def test_invalid_args_before_transport(self):
        with patch.object(self.reader, '_read_rows') as read:
            for args in [(FP, PERSON, 'visit*', 'any'), (FP, ' ', 'visit*', 'both'),
                         (FP, PERSON, 'visit*', 'both', True), (FP, PERSON, 'visit*', 'both', 9),
                         ('bad', PERSON, 'visit*', 'both')]:
                with self.assertRaises(ValueError):
                    self.reader.find_relations(*args)
            for selector in ['', '*', 'v*', 'vi*it', 'visited; SELECT', 'visit**', 'visited,visited', ' visited']:
                with self.assertRaises(ValueError):
                    self.reader.find_relations(FP, PERSON, selector, 'both')
            read.assert_not_called()

    def test_inventory_and_expansion_bounds(self):
        self.labels = ['visit_' + str(n) for n in range(17)]
        with self.assertRaises(ValueError):
            self.search()
        self.assertEqual(len(self.calls), 2)
        self.labels = ['p' + str(n) for n in range(129)]
        with self.assertRaises(ShishuoUnavailable):
            self.search()
        self.labels = ['visited', 'visited']
        with self.assertRaises(ShishuoUnavailable):
            self.search()

    def test_reject_wrong_direction_predicate_or_identity(self):
        for invalid in [row('outgoing'), dict(row('incoming'), graph_id='foreign'),
                        row('incoming', predicate='spoke_to'), None]:
            def invalid_transport(sql, variables, deadline):
                if sql in _QUERIES.values():
                    return [invalid]
                return self.transport(sql, variables, deadline)
            with patch.object(self.reader, '_read_rows', side_effect=invalid_transport):
                with self.assertRaises(ShishuoUnavailable):
                    self.reader.find_relations(FP, PERSON, 'visit*', 'incoming')

    def test_timeout_and_bad_marker_fail_closed(self):
        with patch.object(self.reader, '_read_rows', side_effect=TimeoutError()):
            with self.assertRaises(TimeoutError):
                self.reader.find_relations(FP, PERSON, 'visit*', 'both')
        with patch.object(self.reader, '_read_rows', return_value=[]) as read:
            with self.assertRaises(ShishuoUnavailable):
                self.reader.find_relations(FP, PERSON, 'visit*', 'both')
            self.assertEqual(read.call_count, 1)


def live():
    try:
        c = json.load(sys.stdin)
        reader = ShishuoRelationsReader(c['endpoint'], c['username'], c['password'])
        result = reader.find_relations(c['fingerprint'], c['person'], c.get('selector', 'visit*'), 'both', 4)
        print('LIVE_STATUS=' + result['status'])
        print('MATCHED_PREDICATES=' + ','.join(result['matched_predicates']))
        print('UNMATCHED_SELECTORS=' + ','.join(result['unmatched_selectors']))
        for side, group in result['groups'].items():
            print(side.upper() + '_COUNT=' + str(len(group['claims'])) + ' PARTIAL=' + str(group['partial']))
        if not result['matched_predicates'] or not all(g['claims'] for g in result['groups'].values()):
            print('LIVE_NOT_ACCEPTED: expected both directions for smoke case.')
            return 1
        print('M02.3b LIVE PASS: both directions returned qualified claim records')
        return 0
    except TimeoutError:
        print('LIVE_TIMEOUT: shared deadline exceeded'); return 1
    except Exception:
        print('LIVE_FAILED: transport, corpus or result contract; no credential or payload output'); return 1


if __name__ == '__main__':
    if sys.argv[1:] == ['--live']:
        sys.exit(live())
    unittest.main(verbosity=2)
