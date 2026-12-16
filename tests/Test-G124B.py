"""Core acceptance using only mock HTTP and model-free token fixtures."""
import csv
import io
import json
import sys
import tempfile
import zipfile
from pathlib import Path
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'research/g2/G124B'),str(ROOT/'research/g2')]
import run as r
import import_core
import AnalyzeG124A as a

private=ROOT.parent/'G12.4-B-Core'
check=r.check


def rejects(fn,*args):
    try:
        fn(*args)
    except ValueError:
        return
    raise AssertionError('unsafe path accepted')


class Wire:
    window=8192
    calls=[]
    mismatch=False
    def __init__(self,*args,**kwargs):
        self.status=200
    def request(self,method,path,body=None,headers=None):
        self.path=path
        self.data=json.loads(body) if body else {}
        if path=='/api/chat':
            Wire.window=self.data['options']['num_ctx']
            if not self.data.get('_debug_render_only'):
                Wire.calls.append(body)
    def getresponse(self):
        return self
    def close(self):
        pass
    def read(self):
        if self.path=='/api/version':
            return r.encode({'version':r.VERSION})
        if self.path in ('/api/ps','/api/tags'):
            return r.encode(dict(models=[dict(name=r.MODEL,digest=r.DIGEST,context_length=Wire.window,
                                              size=10,size_vram=9)]))
        if self.path=='/tokenize':
            check(self.data['parse_special'] and self.data['add_special'],'token flags')
            return r.encode(dict(tokens=[1,2,3]))
        check(self.path=='/api/chat' and self.data['_debug_render_only'],'render only')
        return r.encode(dict(model=r.MODEL,_debug_info=dict(rendered_template=
                         '\n'.join(x['content'] for x in self.data['messages']))))
    def __iter__(self):
        text=r.encode(dict(answer='offline fixture',confidence=.4,unresolved=True,source_ids=[])).decode()
        yield r.encode(dict(model=r.MODEL,message=dict(role='assistant',content=text),
            done=True,done_reason='stop',eval_count=1,prompt_eval_count=2 if self.mismatch else 3,
            total_duration=1,load_duration=0,eval_duration=1,prompt_eval_duration=0))+b'\n'


def acceptance(tmp):
    archive=private/'G12.4-B.zip'
    check(r.sha(archive.read_bytes())==(private/'G12.4-B.zip.sha256').read_text().split()[0],'archive pin')
    with zipfile.ZipFile(archive) as z:
        check(set(z.namelist())==r.FILES|{'manifest.json'} and len(z.namelist())==8,'archive members')
        for n in z.namelist():
            data=z.read(n)
            if n in ('HANDOFF.md','protocol.json','run.py','runner.ps1'):
                check(data==(ROOT/'research/g2/G124B'/n).read_bytes().replace(b'\r\n',b'\n'),'code identity')
            (tmp/n).write_bytes(data)
    r.ROOT=tmp
    jobs,route=r.verify()
    protocol=r.parse((tmp/'protocol.json').read_bytes())
    check({k:list(v) for k,v in a.WEIGHTS.items()}==protocol['coefficients'],'contrast freeze')
    check(protocol['equivalence']['margin']==.02 and protocol['reserve']==256,'tolerance')
    frozen=a.read(a.DESIGN/'design.csv')
    mapping=a.read(private/'private-map.csv')
    check([{k:v for k,v in row.items() if k not in ('cell_id','slot')} for row in mapping]==frozen,'96 rows')
    plan=json.loads((ROOT.parent/'G124A-plan.json').read_bytes())
    by_cell={(x['tid'],x['condition'],x['cell']):x for x in plan}
    for x in mapping:
        i=int(x['slot'])-1
        source=by_cell[x['trajectory'],x['regime'],x['cell']]
        check(x['cell_id'] in route[i]['cells'] and jobs[i]==source['body'].encode() and
              r.sha(jobs[i])==x['job_sha256'] and x['arbiter']=='H0','exact request')
    check(len(mapping)==96 and len(by_cell)==96 and not Wire.calls,'blind input')
    check(not any(b'"truth":' in j or b'"category":' in j or b'"regime":' in j for j in jobs),'payload')
    for n in (8192,16384):
        r.validate_fit(n,[1]*(n-256))
        rejects(r.validate_fit,n,[1]*(n-255))
    q=r.parse(jobs[0])
    with patch.object(r,'local',return_value=dict(model=r.MODEL,_debug_info={'rendered_template':'cut'})):
        rejects(r.rendered,12000,q,True)
    with patch.object(r.http.client,'HTTPConnection',Wire),patch.object(r,'runner',return_value=12001):
        rejects(r.backend,11434)
        r.prepare(jobs,route,12000)
        check(not Wire.calls,'generation during preflight')
        r.live(jobs,route,12000)
        rejects(r.live,jobs,route,12000)
        check(Wire.calls==jobs,'generation identity, count and order')
        returned=tmp/'G12.4-B-results.zip'
        import_core.unpack(private,returned,r.sha(returned.read_bytes()),tmp/'joined')
        check(len(a.read(tmp/'joined/joined.csv'))==96,'Core round trip')
        with zipfile.ZipFile(tmp/'G12.4-B-results.zip') as z:
            for line in z.read('SHA256SUMS').decode().splitlines():
                h,name=line.split('  ')
                check(h==r.sha(z.read(name)),'return digest')
            links=list(csv.DictReader(io.StringIO(z.read('capture/links.csv').decode())))
            check(len(links)==96 and all(x['status']=='valid' for x in links),'return coverage')
            for i,job in enumerate(jobs,1):
                check(z.read(f'capture/{i:03}/request.json')==job and z.read(f'capture/{i:03}/response.ndjson'),'raw')
        # Separate mock scratch path for a count mismatch, no HTTP outside the stub.
        scratch=tmp/'mismatch'
        scratch.mkdir()
        Wire.mismatch=True
        rejects(r.capture,12000,jobs[0],route[0],{'tokens':3},scratch,{})
    print('PASS: 96 private joins, 50 wire bodies, 12 contrasts, capacity guards, truncation HOLD, archive and no retry.')


if __name__=='__main__':
    with tempfile.TemporaryDirectory(dir=private) as temp:
        acceptance(Path(temp))
