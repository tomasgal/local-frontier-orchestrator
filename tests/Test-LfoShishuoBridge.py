import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'src' / 'shishuo'))
import io
import json
from unittest.mock import patch
import provider_bridge
from provider_bridge import pack_relations


def claim(side, n, description='fixture'):
    return {'direction': side, 'graph_id': 'claim:fixture-' + str(n), 'story_id': '1.1',
            'claim_id': 'r%03d' % n, 'extraction': {'predicate': 'visited', 'subject': 'A', 'object': 'B',
            'polarity': 'negated', 'modality': 'intended', 'description_sk': description,
            'evidence_ids': ['P1'], 'source_basis': 'narrative'},
            'model_audit': {'verdict': 'contradicted'}, 'repair_candidate_id': None}


def result(a, b, status='OK'):
    return {'status': status, 'fingerprint': 'a'*64,
            'groups': {'incoming': {'claims': a}, 'outgoing': {'claims': b}}}


class BridgeTests(unittest.TestCase):
    def test_utf8_request_framing(self):
        payload = '{"sample":"Žltý – 中文"}'.encode('utf-8')
        bom = b'\xef\xbb\xbf'
        for raw, valid in [(payload, True), (bom + payload, True),
                           (payload + bom, False), (bom + bom + payload, False),
                           (b'\xff' + payload, False)]:
            with self.subTest(valid=valid, length=len(raw)):
                output = io.BytesIO()
                with patch.object(provider_bridge.sys, 'stdin', io.TextIOWrapper(io.BytesIO(raw))), patch.object(provider_bridge.sys, 'stdout', io.TextIOWrapper(output)), patch.object(provider_bridge, 'execute', return_value={'Status':'OK','Hits':[]}) as run:
                    provider_bridge.main()
                    decoded = json.loads(output.getvalue())
                if valid:
                    run.assert_called_once_with({'sample':'Žltý – 中文'})
                    self.assertEqual(decoded, {'Status':'OK','Hits':[]})
                else:
                    run.assert_not_called()
                    self.assertEqual(decoded, {'Status':'UNAVAILABLE','Hits':[],'FailureCode':'REQUEST_DECODE'})

    def test_failure_codes_do_not_expose_exception_text(self):
        for exc, code in [(provider_bridge.ShishuoUnavailable('Invalid Shishuo query response.'), 'RPC_RESPONSE'),
                          (provider_bridge.ShishuoUnavailable('SECRET-DO-NOT-PRINT'), 'RPC_UNAVAILABLE'),
                          (ValueError('SECRET-DO-NOT-PRINT'), 'REQUEST_OR_RELATION_CONTRACT')]:
            input_stream = io.TextIOWrapper(io.BytesIO(b'{}'))
            output_bytes = io.BytesIO()
            output_stream = io.TextIOWrapper(output_bytes)
            with patch.object(provider_bridge.sys, 'stdin', input_stream), patch.object(provider_bridge.sys, 'stdout', output_stream), patch.object(provider_bridge, 'execute', side_effect=exc):
                provider_bridge.main()
            self.assertEqual(json.loads(output_bytes.getvalue()), {'Status':'UNAVAILABLE','Hits':[],'FailureCode':code})

    def test_total_limit_and_fairness(self):
        r = pack_relations(result([claim('incoming', n) for n in range(1,5)],
                                  [claim('outgoing', n) for n in range(5,9)]), 'p','c',4,1024)
        self.assertEqual(r['Status'], 'PARTIAL')
        self.assertEqual(len(r['Hits']), 4)
        self.assertEqual([x['locator'].split(':')[-1] for x in r['Hits']], ['incoming','outgoing']*2)
        self.assertTrue(all(x['polarity']=='DENIES' and x['modality']=='UNSPECIFIED' for x in r['Hits']))
        self.assertIn('"modality":"intended"',r['Hits'][0]['text'])
        self.assertIn('"model_audit_verdict":"contradicted"',r['Hits'][0]['text'])
        self.assertNotIn('role', r['Hits'][0])

    def test_oversize_is_omission_not_truncated_claim(self):
        r = pack_relations(result([claim('incoming',1,'x'*2000)],[]),'p','c',2,1024)
        self.assertEqual(r, {'Status':'PARTIAL','Hits':[]})

    def test_empty_and_unknown_are_distinct(self):
        self.assertEqual(pack_relations(result([],[],'NO_MATCHES'),'p','c',2,1024),{'Status':'OK','Hits':[]})
        self.assertEqual(pack_relations(result([],[],'NO_PREDICATES'),'p','c',2,1024),{'Status':'NO_PREDICATES','Hits':[]})

if __name__=='__main__': unittest.main(verbosity=2)
