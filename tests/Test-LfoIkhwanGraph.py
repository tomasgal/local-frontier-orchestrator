"""Offline graph-reader tests using packaged graph seed (no live DB)."""
import json,sys,unittest, pathlib
ROOT=pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'src/ikhwan'))
from provider_bridge import execute,CORPUS_SHA
SEED=pathlib.Path(sys.argv.pop(2)) if len(sys.argv)>2 and sys.argv[1]=='--seed-dir' else ROOT.parent
if len(sys.argv)>1 and sys.argv[1]=='--seed-dir':sys.argv.pop(1)
N=[{'source_id':x['id'],'payload':x} for x in map(json.loads,(SEED/'ikhwan_kg_node.jsonl').open(encoding='utf-8'))]
E=[{'source_id':x['id'],'payload':x} for x in map(json.loads,(SEED/'ikhwan_kg_edge.jsonl').open(encoding='utf-8'))]
class Reader:
    def __init__(self,*args):pass
    def marker(self):pass
    def read(self,s,v):
        import re
        if 'FROM ikhwan_kg_edge' in s:
            if 'ABOUT' in s:rows=[x for x in E if x['payload']['predicate']=='ABOUT' and x['payload']['to_id']==v['topic']]
            else:rows=[x for x in E if x['payload']['predicate']=='GROUNDED_IN' and x['payload']['from_id'] in v['ids']]
        else:
            rows=[x for x in N if x['source_id'] in v['ids']] if 'ids' in v else [x for x in N if x['payload']['kind'] in ('PROPOSITION','INTERPRETATION','QUESTION')]
        m=re.search(r'LIMIT (\d+)(?: START (\d+))?',s);limit=int(m[1]);offset=int(m[2] or 0);return rows[offset:offset+limit]
def run(topic='all',offset=0,limit=8,reader=Reader):
    return execute(dict(project='ikhwan',corpus='ikhwan',fingerprint=CORPUS_SHA,operation='READ_GRAPH',arguments=dict(topic=topic,offset=offset,limit=limit),max_chars=1024,endpoint='fixture',username='fixture',password='fixture',timeout_ms=2500),reader)
class Tests(unittest.TestCase):
    def test_all_paging(self):
        a=run();b=run(offset=8);self.assertEqual(a['Status'],'PARTIAL');self.assertEqual(b['Status'],'OK');self.assertEqual(len(a['Hits']),8);self.assertEqual(len(b['Hits']),3);self.assertEqual(len({h['source_id'] for h in a['Hits']+b['Hits']}),11)
    def test_variant(self):
        a=run('variant_hell');self.assertEqual(a['Status'],'OK');self.assertEqual({h['source_id'] for h in a['Hits']},{'c_e22_hell','c_gm_variants','c_callatay_interpolation','c_parallel','q_witness'});self.assertTrue(all('PROPOSED' in h['text'] and 'not human approved' in h['attribution'] for h in a['Hits']));self.assertTrue(any('gm2009:pdf89:printed72' in h['text'] for h in a['Hits']))
    def test_topic_no_match(self):self.assertEqual(run('unknown')['Hits'],[])
    def test_invalid(self):
        with self.assertRaises(ValueError):run('x; SELECT * FROM segment')
    def test_missing_source(self):
        class Broken(Reader):
            def read(self,s,v):
                rows=super().read(s,v)
                if 'FROM ikhwan_kg_node' in s and 's138_04' in v.get('ids',[]):return [x for x in rows if x['source_id']!='s138_04']
                return rows
        with self.assertRaises(ValueError):run('variant_hell',reader=Broken)
if __name__=='__main__':unittest.main(verbosity=2)
