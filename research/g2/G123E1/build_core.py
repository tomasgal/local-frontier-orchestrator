"""Core only. No imports from the scoring layer and no calls to a model."""
import json
import random
import secrets
import zipfile
from pathlib import Path
import run

HERE=Path(__file__).resolve().parent
REPO=HERE.parents[2]
DEV=REPO.parent
ARCHIVE='G12.3-E.1.zip'
PACK=('run.py','HANDOFF.md','tickets.json')


def checked(path, expected, lf=False):
    data=path.read_bytes()
    if lf:
        data=data.replace(b'\r\n',b'\n')
    run.check(run.sha(data)==expected,'source hash: '+path.name)
    return data


def prepare():
    # Select from frozen M3 decisions only. No pair score, rating or answer key.
    source=checked(REPO/'tests/fixtures/g123c/sources.jsonl',
        '031b609728b1c8bb3ae63438d6fefc69a1a95f06b36ba55456297a2643f28c8b',True)
    cases=[run.parse(line) for line in source.splitlines()]
    frames=run.parse(checked(DEV/'G123C-run/M3.json',
        '8fa4f071ff542eedefdb037d19847642356ff469aafc8e1c51ef74abab2157fa'))
    pairs=[]
    for serial,c in enumerate(cases,1):
        events=c['events']
        final=[x for x in frames if x['trajectory']==c['name'] and x['step']==len(events)]
        run.check(len(final)==3 and {x['trial'] for x in final}=={0,1,2},'capture')
        result=final[0]['result']
        fp=run.sha('/'.join(f"{serial*100+e['id']:032x}:"+run.sha(e['text'].encode())+':'+
                            run.sha(e['value'].encode()) for e in events).encode())
        run.check(all(x['arm']=='M3' and x['result']==result and x['fingerprint']==fp for x in final)
                  and result['retained']==len(events) and result['authority']=='UNVERIFIED'
                  and result['promoted'] is False,'immutable admission')
        for pair,label in result['pairs'].items():
            if label!='UNKNOWN':
                continue
            sides=[]
            for j in map(int,pair.split(':')):
                e=events[j-1]
                run.check(e['id']==e['turn']==j and e['project']=='lab' and e['epoch']==1
                          and e['op']=='REPORT' and e['role']=='USER_ASSERTION','scope')
                lines=e['text'].splitlines()
                run.check(lines[0]==e['value'] and len(lines) in (1,2),'binding')
                metadata=None
                if len(lines)==2:
                    header=lines[1].split('|')
                    run.check(header[0]=='SOURCE/1' and len(header)==11,'declaration')
                    metadata=dict(zip(run.META,header[1:]))
                sides.append(dict(text=lines[0],metadata=metadata))
            run.check(any(s['metadata'] is None for s in sides),'already resolved')
            pairs.append((c['name'],pair,sides))
    run.check(len(pairs)==5,'five unresolved pairs')
    return pairs


def build(folder):
    pairs=prepare()
    archive=folder/ARCHIVE
    mapping={}
    tasks=[]
    rng=random.SystemRandom()
    for name,pair,sides in pairs:
        orientation=rng.randrange(2)
        for diagnostic in (False,True):
            reverse=bool(orientation)^diagnostic
            code=secrets.token_hex(6)
            a,b=sides[::-1] if reverse else sides
            t=dict(schema='g12-m4-pair-v1',task=code,A=a,B=b)
            tasks.append(t)
            mapping[code]=dict(trajectory=name,pair=pair,reverse=reverse,
                               diagnostic=diagnostic,ticket_sha256=run.sha(run.encode(t)))
    run.check(len(mapping)==10,'duplicate ID')
    rng.shuffle(tasks)
    folder.mkdir(exist_ok=False)
    (folder/'private-key.json').write_bytes(run.encode(mapping))
    payload={name:(HERE/name).read_bytes().replace(b'\r\n',b'\n') for name in PACK[:2]}
    payload['tickets.json']=run.encode(tasks)
    payload['manifest.json']=run.encode({k:run.sha(v) for k,v in payload.items()})
    with zipfile.ZipFile(archive,'x',zipfile.ZIP_DEFLATED) as z:
        for name,value in payload.items():
            z.writestr(name,value)
    digest=run.sha(archive.read_bytes())
    (folder/(ARCHIVE+'.sha256')).write_bytes((digest+'  '+ARCHIVE+'\n').encode())
    (folder/'HANDOFF.md').write_bytes(payload['HANDOFF.md'])
    print(digest)


if __name__=='__main__':
    build(DEV/'G12.3-E.1-Core')
