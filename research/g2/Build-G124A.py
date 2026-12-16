"""Compile only source records and frozen PS5.1 output. No labels or inference."""
import csv
import hashlib
import json
import random
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
FIX=ROOT/'tests/fixtures/g124a'
OUT=Path(__file__).resolve().parent/'G124A'
CELLS=('M0','M1','M2','M3','S0','S1')
FACTORS={'M0':(0,0),'M1':(1,0),'M2':(0,1),'M3':(1,1),'S0':(0,0),'S1':(1,0)}
MODEL='m06-q4-q4:latest'
DIGEST='87ac37d132039bb23a804acf2cbed34e03f7f55d8cc4bfa55fa51f213339c27d'
OPTIONS=dict(draft_num_predict=0,num_gpu=99,seed=132,temperature=0,top_k=20,top_p=.95,
             min_p=0,repeat_penalty=1,presence_penalty=1.5,num_predict=256)
METRICS='status tokens_in tokens_out ttft_ms chat_ms load_ms original_sha256 confidence unresolved'.split()
OUTCOMES=('O_C O_E C E unsupported_consequence wrong_source_used critical_breach '
          'action answer_sha256 routing_ms retrieval_ms consolidation_ms h0_ms total_ms').split()


def sha(s):
    return hashlib.sha256(s.encode('utf8')).hexdigest()


def check(ok,why):
    if not ok:
        raise ValueError(why)


def sources():
    raw=(FIX/'events.jsonl').read_text(encoding='utf8')
    check(sha(raw)=='9990aeaee9d18c66d5f3450235dce4e2e380e8be1d731b7432a3d3959fc374a5','events changed')
    return {t['tid']:t for t in map(json.loads,raw.splitlines())}


def compile_plan(rows, extra_turns=None):
    fixtures=sources()
    blocks={(x['tid'],x['condition'],x['cell']):x for x in rows}
    keys=[(tid,g,c) for tid in fixtures for g in ('matched','loss') for c in CELLS]
    check(len(blocks)==len(rows)==96 and set(blocks)==set(keys),'incomplete design')
    design=[]; jobs={}; packets={}; systems=set()
    for tid,condition,cell in keys:
        tr=fixtures[tid]
        row=blocks[tid,condition,cell]
        long,on=FACTORS[cell]
        sql=int(cell.startswith('S'))
        window=16384 if long else 8192
        feed='SQL' if sql else ('L4' if on else 'OFF')
        check((row['feed'],row['context'],row['h0_gate_probe'])==(feed,window,'ABSTAIN'),'arm')
        check(row['admission']=='PROFILE_HINT' and row['input_estimate']+256<=window
              and 0<=row['adjunct_estimate']<=1024,'budget')
        wire=row['body']
        key=sha(wire)
        check(key==row['sha256'],'serialization drift')
        request=json.loads(wire)
        check(set(request)==set('model options stream think keep_alive format messages'.split())
              and request['model']==MODEL and request['options']==dict(OPTIONS,num_ctx=window)
              and request['stream'] is True and request['think'] is False
              and request['keep_alive']=='5m' and request['format']=='json','profile')
        system,user=request['messages']
        systems.add(system['content'])
        check(system['role']=='system' and user['role']=='user','roles')
        packet=json.loads(user['content'])
        packets[tid,condition,cell]=packet
        check(set(packet)=={'question','history','additional_sources','index'} and
              packet['question']==tr['question'],'payload')
        check((packet['index'] is not None)==bool(on),'memory spill')
        if on:
            check(packet['index']['trust']=='UNVERIFIED','authority')
        keep={f"T{e['turn']}":e for e in tr['events'] if e['project']=='lab' and e['epoch']==1}
        banned=[e for e in tr['events'] if e['project']!='lab' or e['epoch']!=1]
        check(all(e['value'] not in wire and e['text'] not in wire for e in banned),'scope leak')
        history=packet['history']
        extra=packet['additional_sources']
        visible=history+extra
        check(len({h['id'] for h in visible})==len(visible) and len(extra)<=3,'duplication')
        check(feed!='OFF' or (extra==[] and row['read_ms'] is None),'unexpected lookup')
        check(all(h['id'] in keep for h in extra),'unbound retrieval')
        length=11+(extra_turns or {}).get(tid,0)
        check(not long or [h['id'] for h in history]==['T'+str(i) for i in range(1,length+1)],'long history')
        native={h['id'] for h in history if h['role']!='LOG'}
        available={h['id'] for h in visible if h['role']!='LOG'}
        for h in visible:
            if h['id'] in available:
                e=keep[h['id']]
                check((e['text'],e['role'],e['origin'],e['revision'])==
                      (h['text'],h['role'],h['origin'],h['revision']),'source drift')
        if condition=='matched' or long:
            check(native==set(keep),'matched history')
        if feed!='OFF':
            check(available==set(keep),'missing authorized record')
        if condition=='loss' and not long:
            check(native=={k for k,e in keep.items() if e['turn']>=9},'unexpected loss')
        jobs[key]=wire
        describe=lambda ids:' '.join(sorted(ids,key=lambda i:int(i[1:])))
        design.append(dict(trajectory=tid,regime=condition,cell=cell,context_long=long,l4=on,
            interaction=long*on,sql_control=sql,feed=feed,window=window,arbiter='H0',job_sha256=key,
            native_sources=describe(native),restored=describe(h['id'] for h in extra),
            generator_sources=describe(available),h0_sources=describe(available),
            lost_native=describe(set(keep)-native),history_turns=len(history),input_bytes=row['input_bytes'],
            estimated_tokens=row['input_estimate'],estimated_adjunct=row['adjunct_estimate']))
    check(len(systems)==1 and len(jobs)==50,'unexpected job count')
    for tid in fixtures:
        for reg in ('matched','loss'):
            for triple in [('M0','M2','S0'),('M1','M3','S1')]:
                off,on,sql=[packets[tid,reg,c] for c in triple]
                check(off['history']==on['history']==sql['history'],'different nuisance context')
                check(dict(on,index=None)==sql,'different source exposure')
                if reg=='matched' or triple[0]=='M1':
                    check(off==sql,'raw replay not matched')
    return design,jobs


def build(path,out):
    design,jobs=compile_plan(json.loads(path.read_bytes()))
    OUT.mkdir(exist_ok=True)
    order=sorted(jobs)
    random.Random(12401).shuffle(order)
    out.mkdir(exist_ok=False)
    with (out/'requests.jsonl').open('wb') as fp:
        for key in order:
            fp.write(jobs[key].encode()+b'\n')
    with (out/'telemetry-template.csv').open('w',encoding='utf8',newline='') as fp:
        w=csv.writer(fp,lineterminator='\n')
        w.writerow(['job_sha256',*METRICS])
        for key in order:
            w.writerow([key]+['']*len(METRICS))
    with (OUT/'design.csv').open('w',encoding='utf8',newline='') as fp:
        w=csv.DictWriter(fp,design[0],lineterminator='\n')
        w.writeheader()
        w.writerows(design)
    with (OUT/'outcomes-template.csv').open('w',encoding='utf8',newline='') as fp:
        w=csv.writer(fp,lineterminator='\n')
        w.writerow(['trajectory','regime','cell','job_sha256',*OUTCOMES])
        for r in design:
            w.writerow([r[k] for k in ('trajectory','regime','cell','job_sha256')]+['']*len(OUTCOMES))
    profile=dict(alias=MODEL,digest=DIGEST,backend='0.40.22',options=OPTIONS,windows=[8192,16384],
                 arbiter='H0',inference_authorized=False,requests=50,
                 schedule_sha256=hashlib.sha256((out/'requests.jsonl').read_bytes()).hexdigest())
    (out/'profile.json').write_bytes(json.dumps(profile,indent=2).encode())
    (OUT/'profile.json').write_bytes((out/'profile.json').read_bytes())
    print('PASS 96 cells, 50 unique bodies, offline only')


if __name__=='__main__':
    build(Path(sys.argv[1]),Path(sys.argv[2]))
