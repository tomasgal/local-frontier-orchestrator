"""Core: append-only audit and packing. No weights, inference or scoring inputs."""
import csv
import hashlib
import importlib.util
import json
import secrets
import sys
import zipfile
from pathlib import Path
from tokenizers import Tokenizer
from pressure import budget,require,compact
from extend import extend

HERE=Path(__file__).resolve().parent
DEV=HERE.parents[3]
OLD=DEV/'archive-69366c7-G124B'
OUT=DEV/'G12.4-B.1-Core'
spec=importlib.util.spec_from_file_location('planning',HERE.parent/'Build-G124A.py')
a=importlib.util.module_from_spec(spec)
spec.loader.exec_module(a)
def sha(b):
    return hashlib.sha256(b).hexdigest()


def read(path):
    return json.loads(path.read_bytes())


def save_csv(path,rows):
    with path.open('w',encoding='utf8',newline='') as fp:
        w=csv.DictWriter(fp,rows[0],lineterminator='\n')
        w.writeheader()
        w.writerows(rows)


def render(messages):
    return ('<|im_start|>system\nReasoning effort is set to off.<|im_end|>\n'+
            ''.join('<|im_start|>'+m['role']+'\n'+m['content']+'<|im_end|>\n' for m in messages)+
            '<|im_start|>assistant\n<think></think>')


def compile_revision():
    orig=OLD/'G12.4-B.zip'
    require(sha(orig.read_bytes())=='6a0993810f9ed36173abffdd724ac9e4b63a18b315b74d3678da9aa6bfb98352','old archive')
    with zipfile.ZipFile(orig) as z:
        old={n:z.read(n) for n in z.namelist()}
    with (OLD/'private-map.csv').open(encoding='utf8',newline='') as f:
        base=list(csv.DictReader(f))
    previous=old['requests.jsonl'].splitlines()
    extra=extend()
    ext={tid:[{k:v for k,v in x.items() if k!='tid'} for x in extra if x['tid']==tid]
         for tid in {x['tid'] for x in extra}}
    plan=read(DEV/'G124B1-plan.json')
    design,jobs=a.compile_plan(plan,{k:len(v) for k,v in ext.items()})
    require(len(base)==len(design)==96 and len(ext)==6,'matrix')
    bodies={}; linked={}; cells=[]
    for before,d in zip(base,design):
        tid=d['trajectory']
        for field in ('trajectory','regime','cell','context_long','l4','sql_control','arbiter','window',
                      'native_sources','restored','generator_sources','h0_sources','lost_native'):
            require(before[field]==str(d[field]),'factor or exposure drift '+field)
        slot=int(before['slot'])
        prior=previous[slot-1]
        h=d['job_sha256']
        wire=jobs[h].encode()
        require(sha(prior)==before['job_sha256'] and sha(wire)==h,'full body')
        require(bodies.setdefault(slot,wire)==wire,'split deduplication class')
        linked[tid,d['regime'],d['cell']]=h
        cells.append(dict(cell_id=secrets.token_hex(8),slot=slot,**d))
        if tid not in ext:
            require(prior==wire,'control drift')
        x,y=json.loads(prior),json.loads(wire)
        u,v=json.loads(x['messages'][1]['content']),json.loads(y['messages'][1]['content'])
        require(dict(u,history=v['history'])==v,'non-history field')
        x['messages'][1]['content']=y['messages'][1]['content']
        require(x==y,'parameters or system drift')
        if d['context_long']:
            require(u['history']+ext.get(tid,[])==v['history'],'not append-only')
    require(len(bodies)==len(set(bodies.values()))==50,'job count')
    require(len({x['cell_id'] for x in cells})==96,'cell ID')
    ordered=[bodies[i] for i in range(1,51)]
    route=[]
    for slot,wire in enumerate(ordered,1):
        ids=[c['cell_id'] for c in cells if c['slot']==slot]
        secrets.SystemRandom().shuffle(ids)
        link=dict(slot=slot,sha256=sha(wire),window=json.loads(wire)['options']['num_ctx'],cells=ids)
        for t in ext:
            if linked[t,'loss','M0']==link['sha256']:
                link['full_twin']=linked[t,'loss','M1']
        route.append(link)
    tokenizer=DEV/'G124B1-tokenizer.json'
    require(sha(tokenizer.read_bytes())=='acfb8b5f1aefe5b6705cb33f4bd82e0525efcd6c26658f26a15397696983262e','tokenizer')
    tok=Tokenizer.from_file(str(tokenizer))
    def count(messages):
        return len(tok.encode(render(messages),add_special_tokens=True).ids)
    def alt(key,content):
        messages=json.loads(jobs[key])['messages']
        messages[1]['content']=content
        return count(messages)
    counts={k:count(json.loads(v)['messages']) for k,v in jobs.items()}
    audits=budget(ordered,route,counts,alt)
    for result in audits:
        tid=next(c['trajectory'] for c in cells if c['slot']==result['slot'])
        result['trajectory']=tid
        result['old_full']=count(json.loads(previous[next(int(c['slot']) for c in base
            if c['trajectory']==tid and c['cell']=='M1')-1])['messages'])
        require(result['old_full']+256<=8192,'B comparison')
    for cell in cells:
        cell['compat_tokens']=counts[cell['job_sha256']]
    save_csv(HERE/'pressure.csv',sorted(audits,key=lambda r:r['trajectory']))
    save_csv(HERE/'design.csv',[{k:v for k,v in d.items() if k!='cell_id'} for d in cells])
    with (HERE.parent/'G124A/outcomes-template.csv').open(encoding='utf8',newline='') as f:
        template=list(csv.DictReader(f))
    require(len(template)==len(cells),'template count')
    for row in template:
        row['job_sha256']=linked[row['trajectory'],row['regime'],row['cell']]
    save_csv(HERE/'outcomes-template.csv',template)
    schedule=b'\n'.join(ordered)+b'\n'
    profile=json.loads(old['profile.json'])
    profile['schedule_sha256']=sha(schedule)
    payload={name:old[name] for name in ('runner.ps1','protocol.json')}
    payload['engine.py']=old['run.py'].replace(b'G12.4-B-results.zip',b'G12.4-B.1-results.zip')
    payload['run.py']=(HERE/'launch.py').read_bytes().replace(b'\r\n',b'\n').replace(
        b'SCHEDULE_DIGEST',sha(schedule).encode())
    for name in ['HANDOFF.md','pressure.py']:
        payload[name]=(HERE/name).read_bytes().replace(b'\r\n',b'\n')
    payload.update({'requests.jsonl':schedule,'profile.json':compact(profile).encode(),'routing.json':compact(route).encode()})
    payload['manifest.json']=compact({name:sha(content) for name,content in payload.items()}).encode()
    return payload,cells


if __name__=='__main__':
    payload,cells=compile_revision()
    OUT.mkdir(exist_ok=False)
    save_csv(OUT/'private-map.csv',cells)
    archive=OUT/'G12.4-B.1.zip'
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as z:
        for name,value in payload.items():
            z.writestr(name,value)
    digest=sha(archive.read_bytes())
    (OUT/'G12.4-B.1.zip.sha256').write_bytes((digest+'  '+archive.name+'\n').encode())
    (OUT/'HANDOFF.md').write_bytes(payload['HANDOFF.md'])
    print(digest)
