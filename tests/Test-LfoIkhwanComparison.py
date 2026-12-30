"""Synthetic source tests; no live credentials or corpus required."""
import sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src/ikhwan'))
from provider_bridge import *
S='R22-138-04'
segment={'source_id':S,'ordinal':1,'payload':{'id':S,'ar':'Arabic fixture','sk':'Slovak fixture'}}
rasail={'source_id':'RA-H2018-E46-B0237','payload':dict(id='RA-H2018-E46-B0237',epistle=46,block=237,epub_sha256='a'*64,volume=4,kind='paragraph',role='main',section='sect',text='Arabic parallel')}
def page(doc,pdf,printed,text):
    sid=f'{doc}:p{pdf:03d}'
    return {'source_id':sid,'payload':dict(id=sid,document_id=doc,pdf_page=pdf,printed_page=str(printed),text=text,pdf_sha256='b'*64,status='TEXT',author='Fixture author',year=2009,kind='article')}
pages=[page('gm2009',89,72,'a '*512+'note 27 '+ 'b '*600),page('gm2009',72,55,'wrong page'),page('callatay2022',14,44,'interpolation fixture')]
class Fixture:
    marker_calls=0
    def __init__(self,*args):pass
    def marker(self):Fixture.marker_calls+=1
    def target(self,sid):return segment if sid==S else None
    def read(self,sql,v):
        if 'FROM rasail_block' in sql:return [rasail] if v=={'ep':46,'block':237} else []
        if 'FROM scholarship_page' in sql:
            key='printed_page' if 'payload.printed_page =' in sql else 'pdf_page'
            return [x for x in pages if x['payload']['document_id']==v['source'] and x['payload'][key]==v['page']]
        raise AssertionError(sql)
def run(op,args):return execute(dict(corpus='ikhwan',project='ikhwan',fingerprint=CORPUS_SHA,operation=op,arguments=args,max_chars=1024,endpoint='fixture',username='fixture',password='fixture',timeout_ms=2500),Fixture)
def plan(**kw):
    a=dict(first=f'segment:{S}:both:all',second='rasail:46:237:all',third='scholar:gm2009:printed:72:1',fourth='scholar:callatay2022:printed:44:0',limit=5);a.update(kw);return a
class Tests(unittest.TestCase):
    def test_composite(self):
        n=Fixture.marker_calls;r=run('READ_COMPARISON',plan());self.assertEqual(Fixture.marker_calls,n+1);self.assertEqual(r['Status'],'OK');self.assertEqual(len(r['Hits']),5)
        loc=[x['locator'] for x in r['Hits']];self.assertTrue(loc[0].startswith(S+':ar:'));self.assertTrue(loc[1].startswith('RA-H2018-E46-B0237:'));self.assertTrue(loc[2].startswith('gm2009:pdf89:printed72:'));self.assertIn('note 27',r['Hits'][2]['text']);self.assertTrue(loc[3].startswith('callatay2022:pdf14:printed44:'));self.assertTrue(loc[4].startswith(S+':sk:'))
    def test_fair_limit(self):
        r=run('READ_COMPARISON',plan(limit=4));self.assertEqual(r['Status'],'PARTIAL');self.assertEqual(len({h['source_id'] for h in r['Hits']}),4)
    def test_missing(self):
        r=run('READ_COMPARISON',plan(second='rasail:46:238:all'));self.assertEqual(r['Status'],'PARTIAL');self.assertEqual(len(r['Hits']),4)
    def test_missing_chunk(self):
        r=run('READ_COMPARISON',plan(third='scholar:gm2009:printed:72:999'));self.assertEqual(r['Status'],'PARTIAL');self.assertEqual(len(r['Hits']),4)
    def test_printed(self):
        r=run('READ_SCHOLARSHIP_PRINTED',dict(source='gm2009',printed_page=72,offset=1,limit=1));self.assertTrue(r['Hits'][0]['locator'].startswith('gm2009:pdf89:printed72:'));self.assertIn('note 27',r['Hits'][0]['text'])
    def test_pdf(self):
        r=run('READ_SCHOLARSHIP',dict(source='gm2009',page=72,offset=0,limit=1));self.assertEqual(r['Hits'][0]['text'],'wrong page')
    def test_invalid_before_transport(self):
        n=Fixture.marker_calls
        for a in [plan(first='arbitrary SQL'),plan(first='rasail:53:1:0'),plan(first='scholar:unknown:printed:72:0'),plan(first='segment:R22-138-04:both:1001'),plan(second='none',third='none',fourth='none'),plan(limit=3),plan(second='segment:R22-138-04:both:all')]:
            with self.assertRaises(ValueError):run('READ_COMPARISON',a)
        self.assertEqual(Fixture.marker_calls,n)
    def test_alias_dedup(self):
        r=run('READ_COMPARISON',plan(first='scholar:gm2009:pdf:89:1',second='scholar:gm2009:printed:72:1',third='none',fourth='none',limit=2));self.assertEqual(len(r['Hits']),1)
    def test_ambiguous_printed(self):
        pages.append(page('gm2009',90,72,'ambiguous'))
        try:
            with self.assertRaises(ValueError):run('READ_SCHOLARSHIP_PRINTED',dict(source='gm2009',printed_page=72,offset=0,limit=1))
        finally:pages.pop()
if __name__=='__main__':unittest.main(verbosity=2)
