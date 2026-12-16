"""Artificial transport/metric checks only. No human observations."""
import csv
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'research/g2'))
import G12Ratings as g


class Checks(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(dir=ROOT.parent)
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)/'synthetic'
        self.key = g.build(self.root)

    def simulate(self, slots, disagree=False):
        for slot in slots:
            with (self.root/'returns'/f'{slot}.csv').open('w', newline='') as f:
                w = csv.writer(f)
                w.writerow(g.FIELDS)
                for token, meta in self.key['slots'][slot].items():
                    for label in meta['roles']:
                        pair = slot.startswith('p')
                        w.writerow([token,label,1 if disagree and slot=='s1' else 2,2,
                                    'NONE','','fixture','none','DECIDABLE' if pair else '',
                                    ('A' if disagree and slot=='p1' else 'TIE') if pair else ''])

    def attest(self, repeated=False):
        with (self.root/'roster.csv').open('w', newline='') as f:
            w = csv.writer(f)
            w.writerow(['slot','pseudonym','independent_human','blind','no_prior_access'])
            for slot in self.key['slots']:
                w.writerow([slot,'duplicate' if repeated else slot,'YES','YES','YES'])

    def test_blind(self):
        self.assertEqual(g.report(self.root)['status'],'HOLD')
        for s in self.key['slots']:
            with zipfile.ZipFile(self.root/'send'/f'{s}.zip') as z:
                self.assertEqual(set(z.namelist()),{'tasks.md','rubric.md','ratings.csv'})
                text = z.read('tasks.md').decode()
                for term in ('G2 provisional', 'AR0-', 'AR1', 'REVISED', 'reference.json', 'Qwen', 'Gemma'):
                    self.assertNotIn(term,text)
                self.assertEqual(text.count('## '),len(self.key['slots'][s]))
        def order(s):
            return {m['id']:m['roles']['A'] for m in self.key['slots'][s].values()}
        self.assertEqual(order('p1'), order('p2'))
        self.assertEqual(order('p3'), order('p4'))
        self.assertEqual(list(order('p1').values()).count('O'),18)
        self.assertTrue(all(v != order('p3')[k] for k,v in order('p1').items()))

    def test_guardrails(self):
        self.simulate(g.PRIMARY)
        with self.assertRaises(ValueError):
            g.report(self.root)
        self.attest(True)
        with self.assertRaises(ValueError):
            g.report(self.root)
        self.attest()
        path = self.root/'returns/p1.csv'
        with path.open('a') as f:
            f.write(path.read_text().splitlines()[1]+'\n')
        with self.assertRaises(ValueError):
            g.report(self.root)

    def test_disagreement(self):
        self.simulate(g.PRIMARY,True)
        self.attest()
        report=g.report(self.root)
        self.assertEqual(report['status'],'HOLD')
        self.assertEqual(report['adjudication_pending']['p5'],36)
        self.assertEqual(report['agreement']['s1-s2']['C']['exact'],0)
        self.simulate(['p5','s3'])
        result=g.report(self.root)
        self.assertEqual(result['status'],'DESCRIPTIVE_ONLY')
        self.assertEqual(result['arms']['AR1']['NEG_all']['mean'],0)
        self.assertIsNone(result['arms']['AR1']['recall'])
        json.dumps(result,allow_nan=False)

    def test_known_answers(self):
        self.assertEqual(g.agreement([1,2],[2,1],True)['kappa'],-1)
        self.assertIsNone(g.agreement([2],[2])['kappa'])
        self.assertEqual(g.correlation([(1,1),(0,0)])['phi'],1)
        data = {s:({}, {'f':('O' if s in ('p1','p2') else 'R','OPEN')}) for s in g.PRIMARY}
        key = {'slots':{'p1':{'t':{'id':'f','roles':{'A':'O'}}}}}
        self.assertEqual(g.order_effect(data,key)['flip_rate'],1)
        cases, rows, gold, votes = [], [], {}, {}
        for i in range(3):
            cases.append(dict(id=i,original='x',proposal='y'))
            for txt,val in [('x',2 if i==1 else 0),('y',0 if i==1 else 2)]:
                gold[i,g.digest(txt.encode())]=(val,val,'none')
            votes[i]=('O' if i==1 else 'R','OPEN' if i==2 else 'DECIDABLE')
            for arm in ['base','alt']:
                replace=arm=='alt' and i!=2
                t='y' if replace else 'x'
                rows.append(dict(family=i,arm=arm,action='REPLACE' if replace else 'ABSTAIN',
                                 visible=t,sha256=g.digest(t.encode())))
        result=g.measures(cases,rows,gold,votes,['base','alt'])
        arm=result['arms']['alt']
        self.assertEqual([arm[k] for k in ['recall','FPR','protection_breach','abstention_open']],[1]*4)
        self.assertEqual(result['paired']['alt minus base']['mean'],0)


if __name__ == '__main__':
    unittest.main()
