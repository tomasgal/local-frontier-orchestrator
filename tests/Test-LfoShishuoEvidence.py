import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'src' / 'shishuo'))
from evidence import ShishuoEvidenceReader, _rid
from read_only import ShishuoUnavailable
from provider_bridge import pack_evidence

FP = 'a' * 64
STORY = '2.70'
E = ['kg_edge:h' + c*64 for c in 'abc']
G = ['fixture:paragraph:' + str(n) for n in (1, 2)]
N = [_rid(g) for g in G]
META = [{'graph_id': g, 'paragraph': p, 'basis': b} for g,p,b in zip(G, ['P1','P2'], ['narrative','commentary'])]

class Fixture(ShishuoEvidenceReader):
    def __init__(self):
        self.calls = []
        self.adjacency = [E]
        self.meta = [dict(m) for m in META]
        self.marker = FP
        self.story = 'story:' + STORY
        self.mismatch = False
    def _check_marker(self, fingerprint, deadline):
        self.calls.append('marker')
        if fingerprint != self.marker:
            raise ShishuoUnavailable('Invalid or unexpected Shishuo corpus marker.')
    def _read_result(self, sql, vars, deadline):
        self.calls.append(sql)
        assert sql == 'SELECT VALUE ->kg_edge FROM ' + _rid('story:'+STORY) + ';'
        return self.adjacency
    def _read_rows(self, sql, vars, deadline):
        self.calls.append(sql)
        assert vars == {}
        if sql == 'SELECT graph_id,data FROM ' + _rid('story:'+STORY) + ';':
            return [{'graph_id': self.story, 'data': {}}] if self.story else []
        if sql.startswith('SELECT role,out FROM '):
            return [{'role':'contains_evidence','out':n} for n in N] + [{'role':'other','out':'ignored'}]
        if sql.startswith('SELECT graph_id,data.id AS paragraph,'):
            return self.meta
        for m in META:
            if sql == 'SELECT graph_id,data FROM ' + _rid(m['graph_id']) + ';':
                return [{'graph_id':m['graph_id'], 'data': {'id': 'P9' if self.mismatch else m['paragraph'], 'basis':m['basis'], 'text':'Žluťoučký text '+m['paragraph']+'\n'}}]
        raise AssertionError(sql)

class EvidenceTests(unittest.TestCase):
    def test_exact_passage_and_provenance(self):
        f = Fixture()
        r = f.get_evidence(FP, STORY, 'P2')
        self.assertEqual(r['status'], 'OK')
        p = pack_evidence(r, 'p','c',1024)['Hits'][0]
        self.assertEqual(p['text'], 'Žluťoučký text P2\n')
        self.assertEqual(p['locator'], '2.70:P2')
        self.assertEqual(p['scope'], STORY)
        self.assertEqual(p['source_id'], G[1])
        self.assertEqual(p['revision'], FP)
        self.assertIn('commentary', p['attribution'])
        self.assertNotIn('role',p)
        self.assertNotIn('SELECT graph_id,data FROM '+N[0]+';', f.calls)
    def test_all_limit_and_missing(self):
        f = Fixture()
        self.assertEqual(f.get_evidence(FP, STORY, 'all',1)['status'],'PARTIAL')
        self.assertEqual(f.get_evidence(FP, STORY, 'P1,P99')['status'],'PARTIAL')
        self.assertEqual(f.get_evidence(FP, STORY, 'P99')['status'],'NO_MATCHES')
        f.story = None
        self.assertEqual(f.get_evidence(FP, STORY, 'all')['status'],'NO_MATCHES')
    def test_reject_invalid_arguments_before_transport(self):
        for story, p in [('2.70;SELECT','all'),('02.70','all'),(STORY,'P1,P1'),(STORY,'P0'),(STORY,'P1*')]:
            f = Fixture()
            with self.assertRaises(ValueError):
                f.get_evidence(FP,story,p)
            self.assertEqual(f.calls,[])
    def test_fail_closed_scope_and_identity(self):
        for change in (lambda f: setattr(f,'story','story:1.1'),lambda f:setattr(f,'adjacency',[['invalid']]),lambda f:f.meta[0].update(graph_id='unlinked'),lambda f:f.meta[1].update(paragraph='P1'),lambda f:setattr(f,'mismatch',True),lambda f:setattr(f,'marker','b'*64)):
            f=Fixture();change(f)
            with self.assertRaises(ShishuoUnavailable):
                f.get_evidence(FP, STORY,'all')
    def test_oversize_not_truncated(self):
        r=Fixture().get_evidence(FP, STORY,'P1')
        r['paragraphs'][0]['text']='a'*1025
        self.assertEqual(pack_evidence(r,'p','c',1024),{'Status':'PARTIAL','Hits':[]})

if __name__ == '__main__': unittest.main(verbosity=2)
