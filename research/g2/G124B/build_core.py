"""Core-only preparation. No reference data, scores or analysis code in the archive."""
import csv
import importlib.util
import secrets
import zipfile
from pathlib import Path
import run

HERE=Path(__file__).resolve().parent
DEV=HERE.parents[3]
A=HERE.parent/'G124A'
FROZEN=DEV/'G124A-frozen'
spec=importlib.util.spec_from_file_location('planning',HERE.parent/'Build-G124A.py')
planning=importlib.util.module_from_spec(spec)
spec.loader.exec_module(planning)


def local(name):
    return (HERE/name).read_bytes().replace(b'\r\n',b'\n')


def assemble():
    rows=run.parse((DEV/'G124A-plan.json').read_bytes())
    design,jobs=planning.compile_plan(rows)
    with (A/'design.csv').open(encoding='utf8',newline='') as f:
        run.check(list(csv.DictReader(f))==[{k:str(v) for k,v in x.items()} for x in design],'design drift')
    wire=(FROZEN/'requests.jsonl').read_bytes()
    run.check(run.sha(wire)==run.SCHEDULE and len(wire.splitlines())==50,'wire drift')
    run.check({run.sha(line):line.decode() for line in wire.splitlines()}==jobs,'byte mismatch')
    run.check(run.parse((A/'profile.json').read_bytes())==run.parse((FROZEN/'profile.json').read_bytes()),'profile')
    cells={}; route=[]; projected={}
    for d in design:
        code=secrets.token_hex(8)
        run.check(code not in cells,'collision')
        cells[code]=d
        projected[d['trajectory'],d['regime'],d['cell']]=d['job_sha256']
    for i,body in enumerate(wire.splitlines(),1):
        h=run.sha(body)
        ids=[c for c,d in cells.items() if d['job_sha256']==h]
        secrets.SystemRandom().shuffle(ids)
        link=dict(slot=i,sha256=h,window=run.parse(body)['options']['num_ctx'],cells=ids)
        for c in ids:
            d=cells[c]
            if d['regime']=='loss' and d['cell']=='M0' and d['lost_native']:
                link['full_twin']=projected[d['trajectory'],'loss','M1']
        route.append(link)
    payload={name:local(name) for name in ('run.py','runner.ps1','HANDOFF.md','protocol.json')}
    payload.update({'profile.json':(FROZEN/'profile.json').read_bytes(),'requests.jsonl':wire,
                    'routing.json':run.encode(route)})
    run.check(set(payload)==run.FILES,'allowlist')
    payload['manifest.json']=run.encode({k:run.sha(v) for k,v in payload.items()})
    return payload,cells


def main(folder):
    payload,cells=assemble()
    folder.mkdir(exist_ok=False)
    slot={x['sha256']:x['slot'] for x in run.parse(payload['routing.json'])}
    with (folder/'private-map.csv').open('x',encoding='utf8',newline='') as f:
        w=csv.DictWriter(f,['cell_id','slot',*next(iter(cells.values()))],lineterminator='\n')
        w.writeheader()
        for code,row in cells.items():
            w.writerow(dict(cell_id=code,slot=slot[row['job_sha256']],**row))
    archive=folder/'G12.4-B.zip'
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as z:
        for name,data in payload.items():
            z.writestr(name,data)
    h=run.sha(archive.read_bytes())
    run.save(folder/'G12.4-B.zip.sha256',(h+'  '+archive.name+'\n').encode())
    run.save(folder/'HANDOFF.md',payload['HANDOFF.md'])
    print(h)


if __name__=='__main__':
    main(DEV/'G12.4-B-Core')
