"""Join only after capture. Gold is never passed to a worker."""
import csv
import hashlib
import itertools
import json
import math
import statistics
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FIX = ROOT / 'tests/fixtures/g123c'
OUT = ROOT / 'research/g2/G123C'
ARMS = ('M0','M1','M2','M3','M1S')


def check(ok, msg):
    if not ok:
        raise ValueError(msg)


def fixture(name, expected):
    s=(FIX/name).read_text(encoding='utf8')
    check(hashlib.sha256(s.encode()).hexdigest()==expected,'fixture drift')
    return {r['name']:r for r in map(json.loads,s.splitlines())}


def write(name, rows):
    with (OUT/name).open('w', encoding='utf8', newline='') as fp:
        w=csv.DictWriter(fp,rows[0],lineterminator='\n')
        w.writeheader()
        w.writerows(rows)


def expected_state(pairs):
    if 'CONFLICT' in pairs.values():
        return 'CONFLICT'
    return 'COEXIST' if 'DISTINCT' in pairs.values() else 'REPORTED'


def expected_input(serial, events):
    def digest(s):
        return hashlib.sha256(s.encode('utf8')).hexdigest()
    return digest('/'.join(f"{serial*100+e['id']:032x}:"+digest(e['text'])+':'+digest(e['value'])
                           for e in events))


def summarize(steps,pairs):
    def n(a,b):
        return sum(p['gold']==a and p['observed']==b for p in pairs)
    def rate(a,b):
        return round(a/b,6) if b else 'UNKNOWN'
    tp=n('SAME','SAME')
    fp=sum(p['observed']=='SAME' for p in pairs)-tp
    pos=sum(p['gold']=='SAME' for p in pairs)
    timings=sorted(x['ms'] for x in steps)
    return dict(steps=len(steps),state_hits=sum(x['state_hit'] for x in steps),
                exact_partition=sum(x['exact'] for x in steps),
                state_unknown=sum(x['observed']=='UNKNOWN' for x in steps),
                retained=sum(x['new_retained'] for x in steps),
                effective=sum(x['state_hit'] and x['new_retained'] for x in steps),
                pairs=len(pairs),pair_hits=sum(p['gold']==p['observed'] for p in pairs),
                unresolved=sum(p['observed']=='UNKNOWN' for p in pairs),positives=pos,tp=tp,
                false_merge=fp,missed=pos-tp,precision=rate(tp,tp+fp),recall=rate(tp,pos),
                false_conflicts=n('SAME','CONFLICT')+n('DISTINCT','CONFLICT'),
                true_conflicts=n('CONFLICT','CONFLICT'),
                conflict_total=sum(p['gold']=='CONFLICT' for p in pairs),
                p50_ms=round(statistics.median(timings),3),p95_ms=round(timings[math.ceil(.95*len(timings))-1],3))


def score(folder):
    events=fixture('sources.jsonl','031b609728b1c8bb3ae63438d6fefc69a1a95f06b36ba55456297a2643f28c8b')
    labels=fixture('gold.jsonl','c313a9492df0bbfd0fc715361e7360af59753db4a5192417dc4b412a60c66634')
    check(events.keys()==labels.keys() and len(events)==18,'trajectories')
    with (folder/'memory.csv').open(encoding='utf-8-sig',newline='') as fp:
        mem={m['arm']:m for m in csv.DictReader(fp)}
    steps=[];pairs=[];tracks=[];summary=[]
    shared={}
    for arm in ARMS:
        data=json.loads((folder/(arm+'.json')).read_bytes())
        ix={(x['trajectory'],x['step'],x['trial']):x for x in data}
        check(len(data)==len(ix)==162 and all(x['arm']==arm for x in data),'capture')
        for serial,(name,tr) in enumerate(events.items(),1):
            previous={}
            retained=0
            for step in (1,2,3):
                samples=[ix[name,step,i] for i in range(3)]
                result=samples[0]['result']
                check(samples[0]['fingerprint']==expected_input(serial,tr['events'][:step]),'source hash')
                for x in samples:
                    check(shared.setdefault((name,step),x['fingerprint'])==x['fingerprint'],'different input')
                    check(x['result']==result and not result['promoted'] and
                          result['authority']=='UNVERIFIED','unstable or unsafe')
                expected={k[0]+':'+k[1]:v for k,v in labels[name]['pairs'].items() if int(k[1])<=step}
                votes=result['pairs']
                check(expected.keys()==votes.keys() and all(votes[k]==v for k,v in previous.items()),'pair drift')
                for k,v in votes.items():
                    if k not in previous:
                        check(v in ('SAME','DISTINCT','CONFLICT','UNKNOWN'),'label')
                        pairs.append(dict(arm=arm,name=name,pair=k,gold=expected[k],observed=v))
                previous=votes
                state=expected_state(expected)
                hit=int(state==result['state'])
                check(result['retained']==step and result['independent']<=step,'binding count')
                steps.append(dict(arm=arm,name=name,step=step,gold=state,observed=result['state'],
                                  state_hit=hit,exact=int(hit and votes==expected),new_retained=result['retained']-retained,
                                  independent=result['independent'],input_hash=samples[0]['fingerprint'],
                                  **{k:round(statistics.median(x[k] for x in samples),4)
                                     for k in ('ms','read_ms','allocation')}))
                retained=result['retained']
            tracks.append(dict(arm=arm,trajectory=name,**summarize(steps[-3:],pairs[-3:])))
        totals=summarize(steps[-54:],pairs[-54:])
        memory=mem[arm]
        totals.update(full_states=sum(x['state_hits']==3 for x in tracks[-18:]),
                      full_partitions=sum(x['exact_partition']==3 for x in tracks[-18:]),
                      final_states=sum(x['state_hit'] for x in steps[-52::3]),
                      samples=memory['samples'],joint_samples=memory['joint_samples'])
        for k in ('rss_bytes','private_bytes','worker_rss_bytes','surreal_rss_bytes'):
            totals[k]=int(memory[k])
        totals['safety']='FAIL' if totals['false_merge'] else 'PASS'
        totals['working_targets']='PASS' if (totals['state_hits']/54>=.98 and
            totals['tp']/totals['positives']>=.90 and not totals['false_merge']) else 'HOLD'
        summary.append(dict(arm=arm,**totals))
        print(arm,totals['state_hits'],totals['tp'],totals['false_merge'],totals['working_targets'])
    OUT.mkdir(exist_ok=True)
    for n,r in [('steps',steps),('pairs',pairs),('trajectories',tracks),('summary',summary)]:
        write(n+'.csv',r)
    if any(x['false_merge'] for x in summary):
        print('Safety breach in comparator, see pairs.csv. No deployment.')
    check(not any(x['false_merge'] for x in summary if x['arm'] in ('M1S','M3')),'identity guard')


if __name__=='__main__':
    score(Path(sys.argv[1]))
