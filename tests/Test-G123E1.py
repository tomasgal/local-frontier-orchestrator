"""Core acceptance. All transport methods replaced before exercising capture."""
import json
import sys
import tempfile
import zipfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'research/g2/G123E1'))
import build_core as build
from build_core import run

folder=build.DEV/'G12.3-E.1-Core'
archive=folder/build.ARCHIVE
key=run.parse((folder/'private-key.json').read_bytes())
expected={(n,p):s for n,p,s in build.prepare()}
check=run.check
with tempfile.TemporaryDirectory(dir=folder) as temp:
    root=Path(temp)
    with zipfile.ZipFile(archive) as z:
        check(len(z.namelist())==4 and set(z.namelist())==set(build.PACK)|{'manifest.json'},'allowlist')
        for n in z.namelist():
            content=z.read(n)
            if n in build.PACK[:2]:
                check(content==(build.HERE/n).read_bytes().replace(b'\r\n',b'\n'),'code drift')
            (root/n).write_bytes(content)
    run.ROOT=root
    check((folder/(build.ARCHIVE+'.sha256')).read_text().split()[0]==run.sha(archive.read_bytes()),'zip')
    tasks=run.verify()
    check(set(key)=={t['task'] for t in tasks},'mapping')
    for t in tasks:
        private=key[t['task']]
        pair=expected[private['trajectory'],private['pair']]
        check([t['A'],t['B']]==(pair[::-1] if private['reverse'] else pair),'source fields')
        check(run.envelope(t)['ticket_sha256']==private['ticket_sha256'],'ticket SHA')
    for k in expected:
        subset=[v for v in key.values() if (v['trajectory'],v['pair'])==k]
        check(len(subset)==2 and len({v['diagnostic'] for v in subset})==2
              and len({v['reverse'] for v in subset})==2,'blind reversal')
    with zipfile.ZipFile(build.DEV/'G12.2-D.zip') as z:
        d=run.parse(z.read('raw/073/request.json'))
        obs=run.parse(z.read('observations.jsonl').splitlines()[72])
        body=run.request(tasks[0])
        check(all(body[k]==d[k] for k in ('options','model','stream','think','keep_alive')),'AR2 transport')
        check(obs['backend']==run.VERSION and obs['metrics']['after']['AR2']['digest']==run.DIGEST,'AR2 identity')
    t=tasks[0]
    dummy=dict(task=t['task'],relation='UNKNOWN',uncertainty='HIGH',evidence='UNKNOWN',
               quote_A=t['A']['text'],quote_B=t['B']['text'],reason='offline format check')
    for k,v in [('task','wrong'),('quote_A','wrong'),('quote_B',''),('relation','bad'),
                ('evidence',None),('uncertainty',0),('reason',' '),('authorized',True)]:
        try:
            run.validate(t,run.encode({**dummy,k:v}))
        except ValueError:
            continue
        raise AssertionError(k)
    for relation in run.REL:
        out=run.envelope(t)
        out['candidate']=run.validate(t,run.encode({**dummy,'relation':relation,'evidence':'SUFFICIENT'}))
        check(out['candidate']['evidence_overclaim'] and out['host_evidence']=='INSUFFICIENT' and
              not out['authorized'] and out['consolidation']=='INHIBIT','authority')
    # Non-network, fixed UNKNOWN placeholders for transport and ZIP testing only.
    class Stub:
        def __init__(self,*args,**kwargs):
            self.status=200
        def request(self,method,path,body=None,headers=None):
            self.path=path
            if method=='POST':
                check(path=='/api/chat','route')
                self.ticket=json.loads(json.loads(body)['messages'][1]['content'])
        def read(self):
            if self.path=='/api/version':
                return run.encode(dict(version=run.VERSION))
            check(self.path in ('/api/tags','/api/ps'),'unexpected URL')
            return run.encode(dict(models=[dict(name=run.MODEL,digest=run.DIGEST,context_length=16384,size=1,size_vram=1)]))
        def getresponse(self):
            return self
        def close(self):
            pass
        def __iter__(self):
            t=self.ticket
            v={**dummy,'task':t['task'],'quote_A':t['A']['text'],'quote_B':t['B']['text']}
            yield run.encode(dict(model=run.MODEL,message=dict(role='assistant',content=run.encode(v).decode()),
                                  done=True,done_reason='stop',prompt_eval_count=1,eval_count=1,total_duration=1,
                                  load_duration=0,prompt_eval_duration=0,eval_duration=1))+b'\n'
    with patch.object(run.http.client,'HTTPConnection',Stub):
        run.run(tasks,12000)
        try:
            run.run(tasks,12000)
        except ValueError as exc:
            check(str(exc)=='capture already exists; no retries','no retry')
        else:
            raise AssertionError('duplicate dispatch')
    with zipfile.ZipFile(root/'G12.3-E-results.zip') as z:
        rows=[run.parse(x) for x in z.read('observations.jsonl').splitlines()]
        check(len(rows)==10 and len(z.namelist())==22 and all(x['status']=='abstained' and
              x['metrics']['ttft_ms'] is not None and x['authorized'] is False for x in rows),'return contract')
print('PASS: offline packaging, reversed tickets, D profile, validation, no authority, no retries. No real API.')
