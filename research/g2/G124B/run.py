"""MS1-only LOCAL capture. Offline package verification is the default."""
import argparse
import csv
import hashlib
import http.client
import json
import re
import subprocess
import time
import zipfile
from pathlib import Path

ROOT=Path(__file__).resolve().parent
SCHEDULE='77fb6a30f6d95fa6ce75023fdffb473705400fc71263ef23a9651ebe2a38525e'
DIGEST='87ac37d132039bb23a804acf2cbed34e03f7f55d8cc4bfa55fa51f213339c27d'
MODEL='m06-q4-q4:latest'
VERSION='0.40.22'
FILES={'run.py','runner.ps1','profile.json','requests.jsonl','routing.json','HANDOFF.md','protocol.json'}


def check(condition,msg):
    if not condition:
        raise ValueError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def encode(x):
    return json.dumps(x,ensure_ascii=False,allow_nan=False,separators=(',',':')).encode()


def unique(pairs):
    check(len(dict(pairs))==len(pairs),'duplicate key')
    return dict(pairs)


def parse(data):
    return json.loads(data,object_pairs_hook=unique,parse_constant=lambda _:check(False,'nonfinite'))


def save(path,data):
    with path.open('xb') as f:
        f.write(data if isinstance(data,bytes) else encode(data))


def verify():
    hashes=parse((ROOT/'manifest.json').read_bytes())
    check(set(hashes)==FILES,'inventory')
    for name,h in hashes.items():
        check(sha((ROOT/name).read_bytes())==h,'checksum '+name)
    profile=parse((ROOT/'profile.json').read_bytes())
    route=parse((ROOT/'routing.json').read_bytes())
    check(profile['alias']==MODEL and profile['digest']==DIGEST and profile['backend']==VERSION
          and profile['arbiter']=='H0' and profile['windows']==[8192,16384],'profile')
    raw=(ROOT/'requests.jsonl').read_bytes()
    check(sha(raw)==profile['schedule_sha256']==SCHEDULE,'schedule')
    jobs=raw.splitlines()
    check(len(jobs)==len(set(jobs))==len(route)==profile['requests']==50,'jobs')
    codes=[]
    for slot,(body,link) in enumerate(zip(jobs,route),1):
        q=parse(body)
        n=q['options']['num_ctx']
        check(link['slot']==slot and sha(body)==link['sha256'] and link['window']==n,'job identity')
        check(n in profile['windows'] and q['options']==dict(profile['options'],num_ctx=n)
              and q['model']==MODEL and q['stream'] is True and q['think'] is False
              and q['keep_alive']=='5m' and q['format']=='json','settings')
        check([m['role'] for m in q['messages']]==['system','user'] and
              not any('<|' in m['content'] for m in q['messages']),'message boundary')
        check(link['cells'] and all(re.fullmatch('[a-f0-9]{16}',c) for c in link['cells']),'opaque IDs')
        codes.extend(link['cells'])
    check(len(codes)==len(set(codes))==96,'cell coverage')
    return jobs,route


def local(port,path,data=None):
    con=http.client.HTTPConnection('127.0.0.1',port,timeout=240)
    try:
        con.request('GET' if data is None else 'POST',path,None if data is None else encode(data),
                    {'Content-Type':'application/json'})
        r=con.getresponse()
        check(r.status==200,'HTTP '+path+' '+str(r.status))
        return parse(r.read())
    finally:
        con.close()


def backend(port):
    check(1024<=port<=65535 and port!=11434,'dedicated DEV port required')
    check(local(port,'/api/version')['version']==VERSION,'backend version')
    models=local(port,'/api/tags')['models']
    check([x['digest'] for x in models if x['name']==MODEL]==[DIGEST],'model digest')


def resident(port,expected=None):
    models=local(port,'/api/ps')['models'] or []
    if not models and expected is None:
        return None
    check(len(models)==1,'missing or shared instance')
    m=models[0]
    check(m['name']==MODEL and m['digest']==DIGEST and m['context_length'] in (8192,16384),'resident')
    check(expected is None or m['context_length']==expected,'actual capacity')
    return {k:m[k] for k in ('name','digest','context_length','size','size_vram')}


def runner(port,n):
    # Only the loopback child belonging to the selected DEV Ollama server.
    output=subprocess.check_output(['powershell.exe','-NoProfile','-NonInteractive','-ExecutionPolicy',
        'Bypass','-File',str(ROOT/'runner.ps1'),str(port),str(n)],timeout=45)
    return int(output.decode('ascii').strip())


def rendered(port,req,full):
    probe=dict(req,_debug_render_only=True,stream=False)
    if full:
        probe['truncate']=False
    reply=local(port,'/api/chat',probe)
    debug=reply['_debug_info']
    text=debug['rendered_template']
    check(reply['model']==MODEL and not debug.get('image_count') and not reply.get('eval_count')
          and not reply.get('message',{}).get('content'),'render only')
    cursor=0
    for m in req['messages']:
        value=m['content']
        check(text.count(value)==1 and text.find(value)>=cursor,'missing or changed message')
        cursor=text.index(value)+len(value)
    return text


def validate_fit(window,tokens):
    check(tokens and all(type(t) is int and t>=0 for t in tokens),'tokenizer')
    check(len(tokens)+256<=window,'insufficient generation reserve')


def prepare(jobs,route,port):
    backend(port)
    runner(port,0)
    resident(port)
    folder=ROOT/'preflight'
    folder.mkdir()
    facts={}
    # Group only non-generating probes. Never reorder the generation schedule.
    for n in (8192,16384):
        child=None
        for body,link in zip(jobs,route):
            if link['window']!=n:
                continue
            req=parse(body)
            full=rendered(port,req,True)
            default=rendered(port,req,False)
            check(full==default,'unexpected render truncation')
            model=resident(port,n)
            if child is None:
                child=runner(port,n)
            tokens=local(child,'/tokenize',dict(content=full,add_special=True,parse_special=True))['tokens']
            validate_fit(n,tokens)
            render=full.encode()
            base=folder/f"{link['slot']:03}"
            save(base.with_suffix('.txt'),render)
            save(base.with_suffix('.json'),tokens)
            facts[link['sha256']]=dict(window=n,slot=link['slot'],tokens=len(tokens),remaining=n-len(tokens),
                reserve=256,render_sha256=sha(render),token_sha256=sha(encode(tokens)),resident=model)
        check(child==runner(port,n),'runner changed during tokenization')
    # The long OFF twin represents the full history before applying the A budget.
    pressure=[]
    for link in route:
        if 'full_twin' in link:
            count=facts[link['full_twin']]['tokens']
            pressure.append(dict(slot=link['slot'],full_tokens=count,
                physical_overflow=count+256>8192,policy_overflow=count+256+1024>8192))
    check(len(pressure)==6,'pressure controls')
    report=dict(manifest=sha((ROOT/'manifest.json').read_bytes()),backend=VERSION,checks=facts,pressure=pressure)
    save(folder/'passed.json',report)
    print('PASS: 50 tokenized requests; full prompts exceeding 8k with reserve:',
          sum(x['physical_overflow'] for x in pressure),'/ 6')


def read_preflight(route):
    folder=ROOT/'preflight'
    data=parse((folder/'passed.json').read_bytes())
    check(data['manifest']==sha((ROOT/'manifest.json').read_bytes()) and data['backend']==VERSION,'preflight pin')
    check(len(data['checks'])==50,'preflight count')
    for link in route:
        base=folder/f"{link['slot']:03}"
        info=data['checks'][link['sha256']]
        tokens=base.with_suffix('.json').read_bytes()
        check(info['slot']==link['slot'] and info['window']==link['window'] and
              info['render_sha256']==sha(base.with_suffix('.txt').read_bytes()) and
              sha(tokens)==info['token_sha256'] and len(parse(tokens))==info['tokens'],'preflight binding')
        validate_fit(link['window'],parse(tokens))
    check(len(data['pressure'])==6,'preflight incomplete')
    return data


def answer(text,request):
    v=parse(text)
    check(type(v) is dict and set(v)=={'answer','source_ids','confidence','unresolved'},'response fields')
    check(type(v['answer']) is str and v['answer'].strip() and type(v['unresolved']) is bool and
          type(v['confidence']) in (int,float) and 0<=v['confidence']<=1,'response types')
    ids=v['source_ids']
    check(type(ids) is list and all(type(x) is str for x in ids) and len(ids)==len(set(ids)),'sources')
    q=parse(request['messages'][1]['content'])
    visible={x['id'] for x in q['history']+q['additional_sources']}
    return v,sorted(set(ids)-visible)



def capture(port,body,link,checkrow,directory,row):
    start=time.monotonic()
    save(directory/'request.json',body)
    n=link['window']
    row['before']=resident(port)
    con=http.client.HTTPConnection('127.0.0.1',port,timeout=300)
    frames=[]
    sent=time.monotonic()
    try:
        con.request('POST','/api/chat',body,{'Content-Type':'application/json'})
        r=con.getresponse()
        row['http_status']=r.status
        with (directory/'response.ndjson').open('xb') as f:
            for line in r:
                f.write(line)
                if not line.strip():
                    continue
                frame=parse(line)
                check(r.status==200 and frame['model']==MODEL and not frame.get('error'),'transport')
                msg=frame['message']
                check(msg['role']=='assistant' and not msg.get('thinking') and not msg.get('tool_calls'),'unexpected channel')
                if msg['content'] and 'ttft_ms' not in row:
                    row['ttft_ms']=1000*(time.monotonic()-sent)
                    row['slot_first_ms']=1000*(time.monotonic()-start)
                frames.append(frame)
    finally:
        row['chat_ms']=1000*(time.monotonic()-sent)
        con.close()
    check(frames and frames[-1]['done'] and not any(x['done'] for x in frames[:-1]),'incomplete stream')
    last=frames[-1]
    row['frames']=len(frames)
    row['after']=resident(port,n)
    for k in ('done_reason','prompt_eval_count','eval_count','total_duration','load_duration',
              'prompt_eval_duration','eval_duration'):
        row[k]=last[k]
    row.update(tokens_in=row['prompt_eval_count'],tokens_out=row['eval_count'],
               load_ms=row['load_duration']/1e6,
               decode_tok_s=row['eval_count']*1e9/row['eval_duration'] if row['eval_duration'] else None)
    content=''.join(f['message']['content'] for f in frames)
    row['response_sha256']=sha(content.encode())
    row['wire_response_sha256']=sha((directory/'response.ndjson').read_bytes())
    row['count_match']=row['tokens_in']==checkrow['tokens']
    check(row['count_match'] and row['tokens_in']+256<=n and 0<=row['tokens_out']<=256,'token mismatch')
    if row['done_reason']!='stop':
        row.update(status='invalid_response',error='not_stop')
        return
    try:
        v,unknown=answer(content,parse(body))
    except (ValueError,TypeError):
        row.update(status='invalid_response',error='output_contract')
        return
    row.update(status='valid',original_sha256=sha(v['answer'].encode()),confidence=v['confidence'],
               unresolved=int(v['unresolved']),source_ids=v['source_ids'],unavailable_ids=unknown)
    # This pilot has no proposal generator. No H0 edit or advice is authorized.


def export(folder,rows,route):
    fields='job_sha256 status tokens_in tokens_out ttft_ms chat_ms load_ms original_sha256 confidence unresolved'.split()
    with (folder/'telemetry.csv').open('x',encoding='utf8',newline='') as f:
        writer=csv.DictWriter(f,fields,extrasaction='ignore')
        writer.writeheader()
        writer.writerows(rows)
    with (folder/'links.csv').open('x',encoding='utf8',newline='') as f:
        w=csv.writer(f)
        w.writerow(['cell_id','slot','job_sha256','status','response_sha256'])
        for link in route:
            i=link['slot']
            r=rows[i-1] if i<=len(rows) else {}
            for code in link['cells']:
                w.writerow([code,i,link['sha256'],r.get('status','not_attempted'),r.get('response_sha256','')])
    files=[ROOT/n for n in ('manifest.json','profile.json','routing.json','protocol.json')]
    files+=sorted(p for d in (ROOT/'preflight',folder) for p in d.rglob('*') if p.is_file())
    target=ROOT/'G12.4-B-results.zip'
    with zipfile.ZipFile(target,'x',zipfile.ZIP_DEFLATED) as z:
        sums=[]
        for p in files:
            name=p.relative_to(ROOT).as_posix()
            data=p.read_bytes()
            z.writestr(name,data)
            sums.append(sha(data)+'  '+name)
        z.writestr('SHA256SUMS','\n'.join(sums)+'\n')
    save(target.with_suffix('.zip.sha256'),(sha(target.read_bytes())+'  '+target.name+'\n').encode())


def live(jobs,route,port):
    data=read_preflight(route)
    folder=ROOT/'capture'
    check(not folder.exists() and not (ROOT/'G12.4-B-results.zip').exists(),'no replay or resume')
    backend(port)
    runner(port,0)
    folder.mkdir()
    rows=[]
    try:
        with (folder/'observations.jsonl').open('xb') as sink:
            for body,link in zip(jobs,route):
                start=time.monotonic()
                i=link['slot']
                d=folder/f'{i:03}'
                d.mkdir()
                expected=data['checks'][link['sha256']]
                row=dict(slot=i,job_sha256=sha(body),window=link['window'],model=MODEL,digest=DIGEST,
                         version=VERSION,options=parse(body)['options'],expected_tokens=expected['tokens'],
                         cells=link['cells'],status='technical_error',authorized=False,arbiter='H0')
                try:
                    capture(port,body,link,expected,d,row)
                except Exception as exc:
                    row['error']=type(exc).__name__+': '+str(exc)
                    raise
                finally:
                    row['elapsed_ms']=1000*(time.monotonic()-start)
                    rows.append(row)
                    sink.write(encode(row)+b'\n')
                    sink.flush()
                    print(i,row['status'],flush=True)
    finally:
        export(folder,rows,route)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--preflight-ms1',type=int,metavar='DEV_PORT')
    mode.add_argument('--live-ms1',type=int,metavar='DEV_PORT')
    args=parser.parse_args()
    jobs,route=verify()
    print('Integrity PASS: 50 complete requests, 96 cells')
    if args.preflight_ms1 is not None:
        prepare(jobs,route,args.preflight_ms1)
    if args.live_ms1 is not None:
        live(jobs,route,args.live_ms1)
