"""DEV only: transport, not an orchestrator. Offline stub unless an explicit MS1 port is supplied."""
import argparse
import hashlib
import http.client
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import threading
import time
import zipfile

ROOT=Path(__file__).resolve().parents[2]
FIX=ROOT/'tests/fixtures/g125b'
sys.path.insert(0,str(ROOT/'research/g2/G124B'))
import run as local
check=local.check
sha=local.sha
encode=local.encode
parse=local.parse
ARMS=['stable','base','H0','raw','rawH','sql','sqlH','l4','l4H']


def control():
    data=(ROOT/'research/g2/G125A/acceptance.json').read_bytes().replace(b'\r\n',b'\n')
    check(sha(data)=='dd853da8951ca20ef9606d0f4275fc45ce24315dc6590d0f72e1b8da052c6eb7','protocol')
    spec=parse(data)
    check(spec['arms']==ARMS and spec['model']['digest']==local.DIGEST,'profile')
    return spec


def phase(req):
    fmt=req['format']
    if isinstance(fmt,dict) and 'route' in fmt['properties']:
        return 'generate'
    if isinstance(fmt,dict) and 'finding' in fmt['properties']:
        return parse(req['messages'][-1]['content'])['stage']
    if fmt=='json':
        return 'verify' if 'verdict' in req['messages'][0]['content'] else 'proposal'
    raise ValueError('unexpected inference path')


def fake(project,kind,req,fixture):
    # Transport-only fault injection. No holdout or scoring labels on the live path.
    number=int(project['id'][1:])-1001
    right=number%4==1
    a,b=fixture['bad'],fixture['truth']
    if right:
        a,b=b,a
    if kind=='generate':
        return dict(route='LOCAL',answer=a,memory_note='',memory_ops=[])
    if kind=='PRE':
        return dict(finding='CLEAR',kind='NONE',target='',source='',quote='',reason='Fixture')
    if kind=='POST':
        return dict(finding='DEFECT',kind='DEDUCTION',source='REQUEST',target=a,
                    quote=project['question'],reason='Synthetic stress case')
    if kind=='proposal':
        return dict(answer=b)
    return dict(verdict='PASS',reason='Injected pass, including negative controls.')


def generation_status(buf,req):
    # Outer NDJSON corruption is a transport failure, not a model abstention.
    chunks=[parse(line) for line in buf.splitlines() if line.strip()]
    check(chunks and chunks[-1].get('done') is True,'missing completion')
    reason=chunks[-1].get('done_reason')
    check(reason in ('stop','length'),'unexpected completion reason')
    if reason=='length':
        return 'generation_limit'
    content=''.join(x.get('message',{}).get('content','') for x in chunks)
    try:
        obj=parse(content)
    except (ValueError,TypeError):
        return 'malformed_output'
    fmt=req['format']
    if not isinstance(obj,dict) or not set(fmt['required'])<=set(obj) or not set(obj)<=set(fmt['properties']):
        return 'invalid_envelope'
    if obj.get('route')!='LOCAL':
        return 'invalid_route'
    if not isinstance(obj.get('answer'),str) or obj['answer'].strip() in ('','-'):
        return 'invalid_answer'
    if 'memory_note' in obj and not isinstance(obj['memory_note'],str):
        return 'invalid_envelope'
    if 'memory_ops' in obj and not isinstance(obj['memory_ops'],list):
        return 'invalid_envelope'
    return 'valid'


def fault_response(value,reason):
    # Only for explicitly requested, offline transport-negative tests.
    if reason=='generation_limit': return '{', 'length'
    if reason=='malformed_output': return 'not json', 'stop'
    if reason=='invalid_answer': return encode(dict(value,answer='-')).decode(), 'stop'
    if reason=='invalid_route': return encode(dict(value,route='FRONTIER')).decode(), 'stop'
    raise ValueError('unknown fault')


class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass

    def send_data(self,data):
        self.send_response(200)
        self.send_header('Content-Type','application/json; charset=utf-8')
        self.send_header('Content-Length',str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def serve(self):
        s=self.server
        prefix='/'+s.secret+'/'
        if not self.path.startswith(prefix) or s.failed:
            self.send_error(403)
            return
        path=self.path[len(prefix):]
        if self.command=='GET' and path in ('api/tags','api/ps'):
            if s.live:
                obj=local.local(s.live,'/'+path)
            else:
                obj=dict(models=[dict(name=local.MODEL,digest=local.DIGEST,context_length=8192,size=1,size_vram=1)])
            self.send_data(encode(obj))
            return
        if path.startswith('start/') and self.headers.get('Ticket')==s.secret:
            pid,arm=path[6:].split('-')
            check(pid in s.projects and arm in ARMS and (pid,arm) not in s.seen,'dispatch')
            s.seen.add((pid,arm))
            s.pid,s.arm=pid,arm
            s.phases=[]
            s.cell_status=None
            s.blocked_recovery=0
            self.send_data(b'{}')
            return
        if path=='cell-status' and self.command=='GET':
            check(s.arbitration=='H0-DIRECT' and s.cell_status is not None,'missing cell status')
            report=dict(s.cell_status,project=s.pid,arm=s.arm,blocked_recovery=s.blocked_recovery)
            s.cell_reports.append(report)
            self.send_data(encode(report))
            return
        check(path=='api/chat' and self.command=='POST','path')
        length=int(self.headers['Content-Length'])
        check(0<length<250000,'size')
        raw=self.rfile.read(length)
        req=parse(raw)
        # Do not let an incomplete generation trigger another physical inference.
        # Only the existing answer-only recovery shape may be refused as an expected
        # retry; all other extra calls remain hard failures.
        if s.arbitration=='H0-DIRECT' and s.cell_status and s.cell_status['reason']!='valid':
            fmt=req.get('format')
            check(s.phases==['generate'] and s.blocked_recovery==0 and isinstance(fmt,dict)
                  and fmt.get('required')==['answer'] and set(fmt.get('properties',{}))=={'answer'}
                  and req.get('model')==local.MODEL and req.get('think') is False
                  and req.get('messages',[{}])[-1].get('content')==s.projects[s.pid]['question'], 'unexpected call after invalid output')
            s.blocked_recovery+=1
            self.send_error(422,'Experimental no-retry policy')
            return
        kind=phase(req)
        h0=s.arm in ('H0','rawH','sqlH','l4H')
        seq=['PRE','generate','POST','proposal','verify'] if h0 and s.arbitration=='H0' else ['generate']
        check(len(s.phases)<len(seq) and kind==seq[len(s.phases)],'unexpected call: '+str(s.phases)+' '+kind)
        s.phases.append(kind)
        check(req['model']==local.MODEL and not req['think'] and req['stream'] is True,'profile')
        opts=req['options']
        check(opts['num_ctx']==8192 and opts['num_gpu']==99 and opts['seed']==132 and opts['temperature']==0,'placement')
        cap={'PRE':384,'generate':256,'POST':384,'proposal':1536,'verify':256}[kind]
        check(opts['num_predict']==cap,'output budget')
        if kind=='generate':
            check(req['messages'][-1]['content']==s.projects[s.pid]['question'],'request')
            # Identical transport overlay on both versions. Existing explicit values must agree.
            for k,v in s.fixed.items():
                check(opts.get(k,v)==v,'option drift '+k)
                opts[k]=v
        # Canonicalize JSON containers only. Never normalize text, source ordering or roles.
        wire=json.dumps(req,sort_keys=True,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode()
        key=(s.pid,'stable' if s.arm=='stable' else 'dev',kind,sha(wire))
        hit=key in s.cache
        started=time.monotonic()
        if hit:
            buf,uid=s.cache[key]
        else:
            uid=len(s.cache)+1
            check(uid<=(150 if s.arbitration=='H0-DIRECT' else 558),'absolute quota')
            folder=s.out/f'{uid:04}'
            folder.mkdir()
            (folder/'request.json').write_bytes(wire)
            if s.live:
                buf=self.forward(wire,folder,cap)
            else:
                value=fake(s.projects[s.pid],kind,req,s.mock[s.pid])
                content,reason=encode(value).decode(),'stop'
                if s.fault_test and kind=='generate':
                    fault={'p1001':'generation_limit','p1002':'malformed_output','p1003':'invalid_answer','p1004':'invalid_route'}.get(s.pid)
                    if fault: content,reason=fault_response(value,fault)
                buf=encode(dict(model=local.MODEL,done=True,done_reason=reason,
                    message=dict(role='assistant',content=content),
                    prompt_eval_count=1,eval_count=1,total_duration=1,prompt_eval_duration=1,eval_duration=1))+b'\n'
                (folder/'response.ndjson').write_bytes(buf)
            s.cache[key]=(buf,uid)
        if s.arbitration=='H0-DIRECT':
            s.cell_status=dict(slot=uid,reason=generation_status(buf,req))
        if hit or not s.live:
            self.send_data(buf)
        s.trace.append(dict(project=s.pid,arm=s.arm,phase=kind,slot=uid,reused=hit,source=sha(raw),
                            request=key[-1],response=sha(buf),max_output=cap,ms=1000*(time.monotonic()-started)))

    def forward(self,wire,folder,cap):
        s=self.server
        local.backend(s.live)
        req=parse(wire)
        # Reuse B.1 native render/token admission. These probes cannot generate text.
        prompt=local.rendered(s.live,req,True)
        check(prompt==local.rendered(s.live,req,False),'truncation')
        local.resident(s.live,8192)
        port=local.runner(s.live,8192)
        tokens=local.local(port,'/tokenize',dict(content=prompt,parse_special=True,add_special=True))['tokens']
        check(0<len(tokens)<=8192-cap,'overflow')
        (folder/'admission.json').write_bytes(encode(dict(count=len(tokens),render=sha(prompt.encode()),tokens=sha(encode(tokens)))))
        api=http.client.HTTPConnection('127.0.0.1',s.live,timeout=300)
        try:
            api.request('POST','/api/chat',wire,{'Content-Type':'application/json'})
            response=api.getresponse()
            check(response.status==200,'upstream')
            self.send_response(200)
            self.send_header('Content-Type','application/x-ndjson')
            self.end_headers()
            chunks=[]
            with (folder/'response.ndjson').open('xb') as f:
                for line in response:
                    f.write(line)
                    chunks.append(line)
                    self.wfile.write(line)
                    self.wfile.flush()
            last=parse(chunks[-1])
            check(last['done'] and last['model']==local.MODEL and last['done_reason'] in (('stop','length') if s.arbitration=='H0-DIRECT' else ('stop',)) and
                  last['prompt_eval_count']==len(tokens) and last['eval_count']<=cap,'completion')
            local.resident(s.live,8192)
            return b''.join(chunks)
        finally:
            api.close()

    def do_GET(self):
        try:
            self.serve()
        except Exception as exc:
            self.server.failed=str(exc)
            print('Transport HOLD:',repr(exc),flush=True)
            self.close_connection=True

    do_POST=do_GET


def main(args):
    model=control()['model']
    payload=(FIX/'pilot.json').read_bytes()
    check(sha(payload)=='692600116f665cf9e29088a5b620ea56083534f27b2cb6d2d349d74e0ad80b09','pilot drift')
    check(args.project_l4 and 1<=args.limit<=48,'explicit project opt-in required')
    check(not args.fault_test or (args.live_ms1 is None and args.arbitration=='H0-DIRECT' and args.limit==5),'fault test requires offline DIRECT, five projects')
    stable=None
    check(not args.preflight or args.live_ms1 is not None,'preflight requires dedicated DEV backend')
    check(not args.authorize_live or (args.live_ms1 is not None and not args.preflight),'live authorization mismatch')
    if args.stable_archive is not None:
        stable=Path(args.stable_archive).resolve(strict=True)
        check(args.stable_sha256 and sha(stable.read_bytes())==args.stable_sha256.lower(),'stable archive hash')
        with zipfile.ZipFile(stable) as z:
            names=z.namelist()
            check(len(names)==len(set(names)) and all('\\' not in n and not n.startswith('/') and
                  '..' not in n.split('/') and n.split('/')[0] in ('src','config','policy','schema') for n in names)
                  and 'src/QwenChat.ps1' in names and 'config/QwenChat.config.psd1' in names,'stable archive inventory')
            check(z.testzip() is None,'stable archive CRC')
    else:
        check(args.stable_sha256 is None,'stable archive missing')
    if args.live_ms1 is not None:
        check(args.arbitration=='H0-DIRECT','only accepted DIRECT experimental path')
        check(args.preflight != args.authorize_live,'explicit preflight or separate live authorization required')
        check(args.limit==48 and stable is not None,'live schedule and stable archive required')
        check(not (FIX/'offline-only.json').exists(),'offline labels must not enter live package')
        db=ROOT.parent/'G123-surreal.exe'
        check(sha(db.read_bytes())=='3e5e9d363a352be81f5a983d53f0bc0cd77a90e305f01e2fed929987cf79735c','database binary')
        local.backend(args.live_ms1)
        owner=local.runner(args.live_ms1,0)
        state=local.resident(args.live_ms1)
        if args.preflight:
            print('PASS static package and isolated backend admission; no generation; per-request token admission remains mandatory')
            print(encode(dict(profile=model,projects=48,cells=432,physical_cap=150,backend_pid=owner,resident=state,stable_sha256=args.stable_sha256)).decode())
            return
    target=ROOT.parent/args.output
    check(target.resolve().parent==ROOT.parent and target.name.startswith('G125B-'),'new DEV output only')
    target.mkdir(exist_ok=False)
    with HTTPServer(('127.0.0.1',0),Handler) as s:
        s.live=args.live_ms1
        s.arbitration=args.arbitration
        s.fault_test=args.fault_test
        s.cell_status=None
        s.blocked_recovery=0
        s.fixed={k:v for k,v in model.items() if k not in ('alias','digest','backend','context','think','stream')}
        s.fixed['num_ctx']=model['context']
        s.out=target
        s.projects={p['id']:p for p in parse(payload)[:args.limit]}
        if not s.live:
            s.mock={x['id']:x for x in parse((FIX/'offline-only.json').read_bytes())}
        s.seen=set()
        s.secret=secrets.token_hex(24)
        s.cache={}
        s.trace=[]
        s.cell_reports=[]
        s.failed=None
        worker=threading.Thread(target=s.serve_forever,daemon=True)
        worker.start()
        env={k:v for k,v in os.environ.items() if not k.upper().startswith('LFO_')}
        env.update(G125_TICKET=s.secret,TEMP=str(target),TMP=str(target))
        env.pop('G125_STABLE_ARCHIVE',None)
        env.pop('G125_STABLE_SHA256',None)
        if stable is not None:
            env.update(G125_STABLE_ARCHIVE=str(stable),G125_STABLE_SHA256=args.stable_sha256.lower())
        env['PSMODULEPATH']=str(Path(env['SYSTEMROOT'])/'System32/WindowsPowerShell/v1.0/Modules')
        try:
            subprocess.run(['powershell.exe','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass',
                '-File','tests/Invoke-G125B.ps1','-SurrealBinary','../G123-surreal.exe','-OutputFile',str(target/'cells.json'),
                '-Limit',str(args.limit),'-Port',str(s.server_port),'-ProjectL4OptIn','-Arbitration',args.arbitration],cwd=ROOT,env=env,check=True)
            check(not s.failed and len(s.seen)==9*args.limit,'incomplete capture')
            if s.arbitration=='H0-DIRECT':
                rows=parse((target/'cells.json').read_bytes())
                check(len(s.cell_reports)==len(rows)==9*args.limit,'cell status coverage')
                lookup={(x['project'],x['arm']):x for x in s.cell_reports}
                check(len(lookup)==len(rows),'duplicate cell report')
                for row in rows:
                    r=lookup[(row['id'],row['arm'])]
                    check(row['generation_reason']==r['reason'] and row['request_slot']==r['slot'] and row['blocked_recovery']==r['blocked_recovery'],'cell status mismatch')
                if args.fault_test:
                    check(sum(r['generation_status']=='invalid_response' for r in rows)==36 and sum(r['generation_status']=='valid' for r in rows)==9,'fault fixture result')
                    check(all(not r['arbitration'] or r['arbitration']['action']!='REPLACE' for r in rows if r['generation_status']=='invalid_response'),'invalid output revised')
        finally:
            s.shutdown()
            worker.join()
            (target/'trace.json').write_bytes(encode(dict(live=bool(s.live),arbitration=s.arbitration,error=s.failed,calls=s.trace,cell_reports=s.cell_reports)))
    print('physical requests:',len(s.cache),'logical:',len(s.trace))


if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--live-ms1',type=int)
    p.add_argument('--preflight',action='store_true')
    p.add_argument('--authorize-live',action='store_true')
    p.add_argument('--stable-archive')
    p.add_argument('--stable-sha256')
    p.add_argument('--project-l4',action='store_true')
    p.add_argument('--arbitration',choices=['H0','H0-DIRECT'],default='H0')
    p.add_argument('--limit',type=int,default=48)
    p.add_argument('--fault-test',action='store_true')
    p.add_argument('output')
    main(p.parse_args())
