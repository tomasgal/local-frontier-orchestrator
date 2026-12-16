"""Audit the two frozen returns against original packets, then rescore C without fitting."""
import csv
import hashlib
import io
import json
import re
import zipfile
from collections import Counter
from pathlib import Path
from G12Ratings import agreement

ROOT=Path(__file__).resolve().parents[2]
BASE=ROOT/'research/g2/G123C'
OUT=BASE.parent/'G123D'
FIX=ROOT/'tests/fixtures/g123c'
REVIEW=ROOT.parent/'G123C-review'
LABELS=['SAME','DISTINCT','CONFLICT','UNKNOWN']
HASHES=['831ac4ec25515cfc9fe083496ab3051e784aa1a7d0c4523d35a0a1337dd198df',
        '3da4be5ccfa3f35182185299fe06dd5e7bf136560b6cae4aec6db9d538c0406e']


def check(ok,why):
    if not ok:
        raise ValueError(why)


def read(path):
    return json.loads(path.read_bytes())


def fixture(name):
    return {x['name']:x for x in map(json.loads,(FIX/name).read_bytes().splitlines())}


def save(name,rows):
    with (OUT/name).open('w',encoding='utf8',newline='') as fp:
        writer=csv.DictWriter(fp,list(rows[0]),lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)


def display(event):
    lines=event['text'].splitlines()
    check(lines[0]==event['value'],'span')
    if len(lines)==2:
        context=' | '.join([lines[1].split('|')[3],
                            ' to '.join(lines[1].split('|')[4:6]),lines[1].split('|')[6]])
    else:
        context='whole | 20270101 to 20270131 | registry'
    return context+'\n\n'+lines[0]


def panel(n,events,key):
    name=f'ratings_review_{n}.csv'
    data=(REVIEW/name).read_bytes()
    check(hashlib.sha256(data).hexdigest()==HASHES[n-1],name)
    rows=csv.DictReader(io.StringIO(data.decode('utf-8-sig')),strict=True)
    check(rows.fieldnames==['code','relation','reason'],'schema')
    with zipfile.ZipFile(REVIEW/f'review-{n}.zip') as z:
        prompts=z.read('tasks.md').decode().split('## ')[1:]
        blank=list(csv.DictReader(io.StringIO(z.read('ratings.csv').decode('utf-8-sig'))))
    deck={x.splitlines()[0]:x.strip() for x in prompts}
    check(len(deck)==len(prompts)==len(blank)==54 and set(deck)=={v['code'] for v in blank}
          =={code for code,v in key.items() if v['panel']==n},'packet')
    returned={}
    for row in rows:
        code=row['code']
        check(None not in row and code in deck and row['relation'] in LABELS and row['reason'].strip(),'return')
        meta=key[code]
        pair=meta['trajectory'],meta['pair']
        check(pair not in returned,'duplicate')
        a,b=[display(events[pair[0]]['events'][int(i)-1]) for i in pair[1]]
        if meta['reverse']:
            a,b=b,a
        check(deck[code]==f'{code}\n\nA | {a}\n\nB | {b}','mapping '+code)
        returned[pair]=row
    check(len(returned)==54,'coverage')
    dest=OUT/name
    if not dest.exists():
        with dest.open('xb') as f:
            f.write(data)
    check(dest.read_bytes()==data,'byte preservation')
    return returned


def reason_match(a,b):
    if a==b:
        return 'EXACT'
    m=re.fullmatch(r'(.*\()([^()]+) vs ([^()]+)(\)\.)',a)
    if m and m[1]+m[3]+' vs '+m[2]+m[4]==b:
        return 'SWAPPED_ONLY'
    return 'OTHER'


def state(labels):
    for k,out in [('CONFLICT','CONFLICT'),('UNKNOWN','UNKNOWN'),('DISTINCT','COEXIST')]:
        if k in labels:
            return out
    return 'REPORTED'


def main():
    OUT.mkdir(exist_ok=True)
    key=read(REVIEW/'private-key.json')
    events=fixture('sources.jsonl')
    gold={(name,p):v for name,tr in fixture('gold.jsonl').items() for p,v in tr['pairs'].items()}
    p1,p2=(panel(i,events,key) for i in (1,2))
    check(p1.keys()==p2.keys()==gold.keys(),'unpaired')
    mapped=[]
    for k in sorted(gold):
        a,b=p1[k],p2[k]
        check(key[a['code']]['reverse']!=key[b['code']]['reverse'],'orientation')
        mapped.append(dict(trajectory=k[0],pair=k[1],code_1=a['code'],code_2=b['code'],
            gold=gold[k],review_1=a['relation'],review_2=b['relation'],
            reason_match=reason_match(a['reason'],b['reason'])))
    votes={f'review_{n}':{k:v['relation'] for k,v in panel_data.items()}
           for n,panel_data in enumerate((p1,p2),1)}
    comparisons=[];matrices=[];summary=[];tracks=[]
    def compare(truth,other,ref,arm):
        check(truth.keys()==other.keys(),'matrix coverage')
        counts=Counter((truth[k],other[k]) for k in truth)
        for label in LABELS:
            matrices.append(dict(reference=ref,arm=arm,row=label,**{v:counts[label,v] for v in LABELS}))
        ag=agreement(list(truth.values()),[other[k] for k in truth])
        comparisons.append(dict(reference=ref,arm=arm,n=ag['n'],matched=sum(counts[k,k] for k in LABELS),
                                agreement=ag['exact'],kappa=ag['kappa']))
    compare(votes['review_1'],votes['review_2'],'review_1','review_2')
    with (BASE/'pairs.csv').open(encoding='utf8') as fp:
        pairs=list(csv.DictReader(fp))
    with (BASE/'steps.csv').open(encoding='utf8') as fp:
        steps=list(csv.DictReader(fp))
    for ref,labels in votes.items():
        compare(gold,labels,'gold',ref)
        for arm in ['M0','M1','M2','M3','M1S']:
            results={(r['name'],r['pair'].replace(':','')):r['observed'] for r in pairs if r['arm']==arm}
            observed={(r['name'],int(r['step'])):r['observed'] for r in steps if r['arm']==arm}
            check(len(observed)==54 and set(results.values())<=set(LABELS),'C snapshot')
            compare(labels,results,ref,arm)
            complete=final=hits=exact=0
            for name in events:
                states=[];correct=[]
                for i in (1,2,3):
                    keys=[k for k in labels if k[0]==name and int(k[1][-1])<=i]
                    check(len(keys)==i*(i-1)//2,'prefix pair cardinality')
                    states.append(int(state([labels[k] for k in keys])==observed[name,i]))
                    correct.append(int(states[-1] and all(results[k]==labels[k] for k in keys)))
                hits+=sum(states)
                exact+=sum(correct)
                final+=states[-1]
                complete+=int(all(states))
                tracks.append(dict(reference=ref,arm=arm,name=name,states=sum(states),exact=sum(correct),
                                   final=states[-1],complete=int(all(states))))
            tp=sum(results[k]==labels[k]=='SAME' for k in labels)
            pos=list(labels.values()).count('SAME')
            predicted=list(results.values()).count('SAME')
            summary.append(dict(reference=ref,arm=arm,n=len(labels),pair_hits=sum(results[k]==labels[k] for k in labels),
                unknown=list(results.values()).count('UNKNOWN'),tp=tp,positives=pos,predicted=predicted,
                precision=tp/predicted if predicted else 'UNKNOWN',recall=tp/pos if pos else 'UNKNOWN',
                false_merges=predicted-tp,false_conflicts=sum(results[k]=='CONFLICT' and labels[k]!='CONFLICT' for k in labels),
                states=hits,exact=exact,complete=complete,final=final))
    # Exact reference parity must reproduce the historical C endpoint denominators.
    with (BASE/'summary.csv').open(encoding='utf8') as fp:
        old={r['arm']:r for r in csv.DictReader(fp)}
    for row in summary:
        if votes[row['reference']]==gold:
            for now,prior in [('pair_hits','pair_hits'),('states','state_hits'),('exact','exact_partition'),
                              ('complete','full_states'),('final','final_states'),('tp','tp'),
                              ('false_merges','false_merge'),('false_conflicts','false_conflicts')]:
                check(row[now]==int(old[row['arm']][prior]),'G12.3-C parity: '+now)
    for name,rows in [('mapping',mapped),('agreement',comparisons),('matrices',matrices),
                      ('results',summary),('trajectories',tracks)]:
        save(name+'.csv',rows)
    print(Counter(x['reason_match'] for x in mapped))


if __name__=='__main__':
    main()
