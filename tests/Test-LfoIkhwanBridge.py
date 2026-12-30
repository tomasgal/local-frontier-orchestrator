"""Synthetic reader tests; no corpus or credentials in fixtures."""
import sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'src/ikhwan'))
from provider_bridge import *
S='R22-135-01';S2='R22-135-02'
class Fixture:
    def __init__(self,*args):pass
    def marker(self):pass
    def target(self,sid):return {'source_id':S,'ordinal':1} if sid==S else None
    def read(self,sql,variables):
        if 'FROM commentary' in sql:return [{'source_id':'C-1','segment_ids':[S],'payload':{'id':'C-1','segment_ids':[S],'title':'Fixture title','text_sk':'Fixture note'}}]
        if 'string::contains' in sql:return [{'source_id':S,'ordinal':1,'payload':{'id':S,'ar':'fixture','sk':'Sk text with needle'}}]
        return [{'source_id':S,'ordinal':1,'payload':{'id':S,'ar':'AR '+ 'a '*800,'sk':'SK test'}},{'source_id':S2,'ordinal':2,'payload':{'id':S2,'ar':'AR neighbour','sk':'SK neighbour'}}]
class Tests(unittest.TestCase):
    def run_op(self,op,args):return execute({'corpus':'ikhwan','project':'ikhwan','fingerprint':CORPUS_SHA,'operation':op,'arguments':args,'max_chars':1024,'endpoint':'fixture','username':'fixture','password':'fixture','timeout_ms':2500},Fixture)
    def test_chunks(self):
        s='hello '+('🦉 x '*900);parts=list(chunks(s,1024));self.assertEqual(''.join(x[2] for x in parts),s);self.assertTrue(all(units(x[2])<=1024 and s[x[0]:x[1]]==x[2] for x in parts))
    def test_passage(self):
        a={'segment':S,'language':'both','before':0,'after':1,'offset':0,'limit':2};r=self.run_op('READ_PASSAGE',a);self.assertEqual(r['Status'],'PARTIAL');self.assertEqual(len(r['Hits']),2);a['offset']=2;r=self.run_op('READ_PASSAGE',a);self.assertEqual(r['Hits'][0]['text'],'SK test');self.assertEqual(r['Hits'][1]['source_id'],S2)
    def test_search(self):
        r=self.run_op('FIND_PASSAGES',{'query':'needle','language':'sk','offset':0,'limit':2});self.assertEqual(r['Hits'][0]['text'],'Sk text with needle')
    def test_notes(self):
        r=self.run_op('READ_EDITORIAL',{'segment':S,'layer':'commentary','offset':0,'limit':2});self.assertEqual(len(r['Hits']),2);self.assertIn('not primary',r['Hits'][1]['attribution'])
    def test_explicit_project_binding(self):
        req={'corpus':'ikhwan','project':'knowledge','fingerprint':CORPUS_SHA,'operation':'READ_PASSAGE','arguments':{'segment':S,'language':'sk','before':0,'after':0,'offset':0,'limit':2},'max_chars':1024,'endpoint':'fixture','username':'fixture','password':'fixture','timeout_ms':2500}
        r=execute(req,Fixture);self.assertEqual(r['Hits'][0]['project_id'],'knowledge')
        req['project']='../bad'
        with self.assertRaises(ValueError):execute(req,Fixture)
    def test_invalid(self):
        with self.assertRaises(ValueError):self.run_op('READ_EDITORIAL',{'segment':S,'layer':'segment','offset':0,'limit':2})
        with self.assertRaises(ValueError):self.run_op('READ_PASSAGE',{'segment':S,'language':'both','before':0,'after':5,'offset':0,'limit':2})
        with self.assertRaises(ValueError):Reader('http://127.0.0.1:18080','root','fixture',2500)
        with self.assertRaises(ValueError):Reader('http://example.invalid:18080',USER,'fixture',2500)
if __name__=='__main__':unittest.main(verbosity=2)
