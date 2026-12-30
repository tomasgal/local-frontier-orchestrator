"""Synthetic offline checks for M07.4; actual SurrealQL/Ollama need live checks."""
import sys,unittest,re
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src/ikhwan'))
import provider_bridge as b
S='R22-160-01';TEXT='First. Exact primary passage. Last.'
source={'source_id':S,'payload':{'id':S,'ar':TEXT,'sk':'Slovenský text.'}}
def node(id,kind,**kw):return {'source_id':id,'payload':dict(id=id,kind=kind,label=id,**kw)}
def claim(id,kind='INTERPRETATION'):return node(id,kind,text='Provisional '+id,attribution='fixture',basis='CURATOR_INFERENCE',modality='HYPOTHETICAL',status='PROPOSED')
anchor=node('s1','SOURCE_ANCHOR',table='segment',field='ar',source_id=S,cp_start=7,cp_end=29,revision=b.CORPUS_SHA,excerpt_sha256=b.digest(TEXT[7:29]),locator=f'{S}:ar:cp7-29')
N=[claim('q','QUESTION'),claim('h1'),claim('h2'),claim('h3'),anchor,node('c','CONCEPT',arabic='مصطلح')]
def edge(i,a,p,z):return {'source_id':f'e{i}','payload':dict(id=f'e{i}',from_id=a,predicate=p,to_id=z)}
E=[edge(1,'h1','ELABORATES','q'),edge(2,'h2','ELABORATES','q'),edge(3,'h3','ELABORATES','q'),edge(4,'h1','GROUNDED_IN','s1'),edge(5,'h2','GROUNDED_IN','s1'),edge(6,'h1','ABOUT','c')]
key,meta,text=next(b.index_items('segment',source));idx={'source_id':key,'payload':meta,'language':'ar','score':1}
kgkey,kgmeta,_=next(b.index_items('ikhwan_kg_node',N[1]));kgidx={'source_id':kgkey,'payload':kgmeta,'language':'graph','score':1}
M={'schema':b.INDEX_SCHEMA,'state':'READY','model':b.EMBED_MODEL,'model_digest':'a'*64,'generation':'b'*64,'dimensions':16,'port':11434,'include_rasail':False}
class Fixture:
    def __init__(self,*args):self.deadline=b.time.monotonic()+10
    def marker(self):pass
    def read(self,s,v):
        if 'FROM ikhwan_kg_edge' in s:
            def keep(x):
                p=x['payload'];ids=v['ids'];pred=v['pred']
                match=(('payload.from_id IN $ids' in s and p['from_id'] in ids) or ('payload.to_id IN $ids' in s and p['to_id'] in ids))
                return match and (pred=='all' or p['predicate']==pred) and ("payload.predicate != 'ABOUT'" not in s or p['predicate']!='ABOUT' or p['to_id']==v['root'])
            return [x for x in E if keep(x)]
        if 'FROM ikhwan_kg_node' in s:return [x for x in N if x['source_id'] in v.get('ids',[v.get('sid')])]
        if 'FROM segment' in s:return [source] if v['sid']==S else []
        if 'FROM '+b.INDEX_MANIFEST in s:return [{'payload':M}]
        if 'FROM '+b.INDEX_TABLE in s:return [kgidx] if v['scope']=='graph' else [idx]
        raise AssertionError(s)
def run(op,args,reader=Fixture):return b.execute(dict(corpus='ikhwan',project='ikhwan',fingerprint=b.CORPUS_SHA,operation=op,arguments=args,max_chars=1024,endpoint='fixture',username='fixture',password='fixture',timeout_ms=4500),reader)
class Tests(unittest.TestCase):
    def test_exact(self):
        self.assertIn('PROPOSED',run('READ_GRAPH_NODE',dict(node='h1',offset=0,limit=1))['Hits'][0]['text'])
        self.assertEqual(run('READ_GRAPH_NODE',dict(node='missing',offset=0,limit=1))['Hits'],[])
    def test_hypotheses(self):
        a=dict(node='q',direction='in',predicate='ELABORATES',depth=1,offset=0,limit=8);r=run('READ_GRAPH_RELATIONS',a)
        self.assertEqual([x['source_id'] for x in r['Hits']],['e1','e2','e3']);self.assertTrue(all('ELABORATES' in h['text'] and 'PROPOSED' in h['text'] for h in r['Hits']))
        a['limit']=2;self.assertEqual(run('READ_GRAPH_RELATIONS',a)['Status'],'PARTIAL')
    def test_anchors(self):
        r=run('READ_GRAPH_SOURCES',dict(node='q',depth=2,offset=0,limit=8));self.assertEqual(len(r['Hits']),1);self.assertEqual(r['Hits'][0]['text'],TEXT[7:29]);self.assertEqual(r['Hits'][0]['locator'],f'{S}:ar:cp7-29')
        self.assertEqual(run('READ_GRAPH_SOURCES',dict(node='s1',depth=1,offset=0,limit=8))['Hits'],r['Hits'])
    def test_tamper(self):
        class Bad(Fixture):
            def read(self,s,v):
                if 'FROM segment' in s:return [{'source_id':S,'payload':dict(source['payload'],ar='X'*len(TEXT))}]
                return super().read(s,v)
        with self.assertRaises(ValueError):run('READ_GRAPH_SOURCES',dict(node='s1',depth=1,offset=0,limit=8),Bad)
    def test_invalid(self):
        for a in [dict(node='q; SELECT *',depth=1,offset=0,limit=8),dict(node='q',depth=3,offset=0,limit=8)]:
            with self.assertRaises(ValueError):run('READ_GRAPH_SOURCES',a)
    def test_search(self):
        a=dict(query='primary passage',mode='lexical',scope='ar',offset=0,limit=4)
        self.assertEqual(run('SEARCH_SOURCES',a)['Hits'][0]['text'],TEXT)
        with patch.object(b,'model_digest',return_value='a'*64),patch.object(b,'embed_texts',return_value=[[1.0]*16]):
            a['mode']='hybrid';self.assertEqual(run('SEARCH_SOURCES',a)['Hits'][0]['text'],TEXT)
            r=run('SEARCH_GRAPH',dict(query='hypothesis',mode='hybrid',enrich=True,offset=0,limit=4));self.assertIn('ELABORATES',r['Hits'][0]['text'])
        with patch.object(b,'model_digest',return_value='c'*64):
            with self.assertRaises(ValueError):run('SEARCH_SOURCES',a)
    def test_scholarship_exact_record(self):
        sid='gm2009:p089';text='Animals and their suffering.';revision='d'*64
        row={'source_id':sid,'payload':{'id':sid,'document_id':'gm2009','pdf_page':89,'printed_page':'72','author':'Goodman and McGregor','year':2009,'kind':'translation','status':'TEXT','text':text,'pdf_sha256':revision}}
        k,meta,_=next(b.index_items('scholarship_page',row))
        record={'source_id':k,'payload':meta,'language':'scholarship','score':3}
        sql='SELECT source_id, payload FROM scholarship_page:r_'+b.digest(sid)[:32]+';'
        class Scholarly(Fixture):
            def read(self,s,v):
                if 'FROM '+b.INDEX_TABLE in s:return [record]
                if s==sql:
                    assert v=={}
                    return [row]
                return super().read(s,v)
        args=dict(query='animals',mode='lexical',scope='scholarship',offset=0,limit=4)
        self.assertEqual(run('SEARCH_SOURCES',args,Scholarly)['Hits'][0]['text'],text)
        class Missing(Scholarly):
            def read(self,s,v):
                if s==sql:return []
                return super().read(s,v)
        with self.assertRaises(ValueError):run('SEARCH_SOURCES',args,Missing)
        class Wrong(Scholarly):
            def read(self,s,v):
                if s==sql:return [dict(row,source_id='gm2009:p090')]
                return super().read(s,v)
        with self.assertRaises(ValueError):run('SEARCH_SOURCES',args,Wrong)
    def test_normalization_and_rrf(self):
        self.assertEqual(b.normalize_search(' أَلْعَالَم  Ľudský '),'العالم ludsky')
        x,y,z=[{'source_id':s} for s in 'xyz'];self.assertEqual(b.rrf([x,y],[z,y])[0],y)
    def test_chunk_metadata(self):
        for _,p,t in b.index_items('segment',source):
            self.assertEqual(source['payload'][p['field']][p['cp_start']:p['cp_end']],t);self.assertEqual(b.digest(t),p['excerpt_sha256'])
if __name__=='__main__':unittest.main(verbosity=2)
