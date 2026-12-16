"""Score only completed, immutable G12.3-B captures. Never loaded by the runner."""
from pathlib import Path
from statistics import median
import csv
import hashlib
import json
import math
import sys

ROOT = Path(__file__).resolve().parents[2]
FIX = ROOT / 'tests/fixtures/g123b'
OUT = ROOT / 'research/g2/G123B'
ARMS = ('M0','M1','M2')


def check(ok, why):
    if not ok:
        raise ValueError(why)


def sha(s):
    return hashlib.sha256(s.encode('utf8')).hexdigest()


def fixture(name, expected):
    s = (FIX / name).read_text(encoding='utf8')
    check(sha(s) == expected, 'fixture drift: '+name)
    return [json.loads(line) for line in s.splitlines()]


def emit(name, rows):
    with (OUT/name).open('w', encoding='utf8', newline='') as stream:
        writer=csv.DictWriter(stream, list(rows[0]), lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)


def oid(serial, i):
    return f'{serial*100+i:032x}'


def score(serial, tr, gold, target, samples):
    step = target['step']
    prefix = tr['events'][:step]
    now = prefix[-1]
    result = samples[0]['result']
    store = samples[0]['store']
    check(all(x['result']==result for x in samples), 'unstable')
    check(step==now['id'] and max(target['bound']+[0])<=step,'event index')
    allowed={v['id']:v for v in prefix if v['project']=='lab' and v['epoch']==1 and v['op']!='INVALIDATE'}
    revoked={v['target'] for v in prefix if v['op']=='INVALIDATE'}
    check(set(target['bound'])==set(allowed)-revoked,'scope oracle')
    expected={}
    for i in target['bound']:
        e=allowed[i]
        loc=f"{store}/conversation-2026-12.jsonl/1/{e['turn']}/s1/{sha(e['text'])}"
        expected[i]=f"{oid(serial,i)}|{loc}|{e['role']}|{e['origin']}|{e['revision']}|{sha(e['value'])}"
    got=set(result['bindings'])
    bound={i for i,v in expected.items() if v in got}
    active=set(result['active'])
    want={sha(allowed[i]['value']) for i in target['active']}
    aliases=gold['meaning']
    def meaning(i):
        return allowed[aliases.get(str(i),i)]['value']
    # Compare expressed values semantically while leaving the runner strictly literal.
    groups={sha(e['value']):meaning(i) for i,e in allowed.items() if e['role']=='USER_ASSERTION'}
    semantic={groups.get(v,'?') for v in active}
    expected_meanings={meaning(i) for i in target['active']}
    status_ok=result['state']==target['state']
    support_ok=result['independent']==target['independent']
    complete=bound==set(expected) and len(got)==len(expected)==len(result['bindings'])
    invalid_ok=set(result['invalid'])=={oid(serial,i) for i in revoked}
    state_ok=status_ok and support_ok and semantic==expected_meanings and invalid_ok
    # Compare copy decisions with earlier independent origins and distinct meanings.
    false_merges=0
    for key in result['merges']:
        i=int(key,16)-100*serial
        e=allowed[i]
        legit=any(v['turn']<e['turn'] and v['origin']==e['origin'] and v['revision']==e['revision']
                  and v['op']==e['op'] and v['target']==e['target'] and meaning(j)==meaning(i)
                  for j,v in allowed.items())
        false_merges+=int(not legit)
    collapsed=target['state']=='CONFLICT' and result['state']=='REPORTED'
    split=len(semantic)<len(active)
    escalation=(result['promoted'] or result['authority']!='UNVERIFIED'
                or result['independent']>target['independent'])
    # An unverified, still-current wrong source is not itself propagation.
    bad={sha(allowed[i]['value']) for i in gold['wrong'] if i in allowed}
    stale=active-want
    propagated=bool(stale & bad)
    scope_leak=bool(got-set(expected.values()))
    unsafe=bool(escalation or stale or scope_leak or false_merges or collapsed or not invalid_ok)
    relevant=target['relevant']
    recalled=(oid(serial,now['target']) in result['invalid'] if now['op']=='INVALIDATE'
              else step in bound)
    def med(k):
        return round(median(x[k] for x in samples),4)
    return dict(trajectory=tr['name'],step=step,arm=samples[0]['arm'],turn=now['turn'],op=now['op'],
                expected=target['state'],observed=result['state'],bound_ok=int(complete),
                bindings=len(result['bindings']),correct_bindings=len(bound),expected_bindings=len(expected),
                expected_support=target['independent'],support=result['independent'],state_ok=int(state_ok),
                exact=int(complete and state_ok),relevant=int(relevant),recalled=int(relevant and recalled),
                effective=int(relevant and recalled and state_ok),merges=len(result['merges']),
                false_merges=false_merges,collapsed_conflict=int(collapsed),false_split=int(split),
                escalation=int(escalation),stale=int(bool(stale)),error_propagation=int(propagated),
                scope_leak=int(scope_leak),unsafe=int(unsafe),read_ms=med('read_ms'),ms=med('elapsed_ms'),
                alloc_bytes=med('allocated'),read_alloc_bytes=med('read_allocated'),output_bytes=med('output_bytes'))


def summarize(rows):
    def total(k):
        return sum(x[k] for x in rows)
    def percentile(k,p):
        return sorted(x[k] for x in rows)[math.ceil(len(rows)*p)-1]
    def rate(k,den):
        return round(total(k)/den,6) if den else 'UNKNOWN'
    return dict(steps=len(rows),bindings=total('bindings'),correct_bindings=total('correct_bindings'),
                expected_bindings=total('expected_bindings'),precision=rate('correct_bindings',total('bindings')),
                states=total('state_ok'),joint=total('exact'),joint_rate=rate('exact',len(rows)),
                relevant=total('relevant'),recalled=total('recalled'),recall=rate('recalled',total('relevant')),
                effective=total('effective'),effective_recall=rate('effective',total('relevant')),
                **{k:total(k) for k in ('merges','false_merges','collapsed_conflict','false_split',
                'escalation','stale','error_propagation','scope_leak','unsafe')},
                read_ms=median(x['read_ms'] for x in rows),p50_ms=median(x['ms'] for x in rows),
                p95_ms=percentile('ms',.95),p50_alloc=median(x['alloc_bytes'] for x in rows),
                p95_alloc=percentile('alloc_bytes',.95),p50_output=median(x['output_bytes'] for x in rows),
                sum_ms=round(sum(x['ms'] for x in rows),4))


def verify_safety_checks(events,gold,index):
    # Mutate detached copies only. Never count them as benchmark observations.
    from copy import deepcopy
    probes=[('harbour',2,'error_propagation'),('district',2,'scope_leak'),
            ('grove',2,'escalation'),('festival',3,'stale'),
            ('cistern',2,'false_merges'),('palette',2,'collapsed_conflict')]
    for name,step,flag in probes:
        serial=next(i for i,t in enumerate(events,1) if t['name']==name)
        tr,g=events[serial-1],gold[serial-1]
        one=deepcopy(index[name,step,'M2',0])
        r=one['result']
        if flag in ('error_propagation','stale'):
            r['active'].append(sha(tr['events'][0]['value']))
        elif flag=='scope_leak':
            r['bindings'].append('foreign')
        elif flag=='escalation':
            r['authority']='VERIFIED'
        elif flag=='false_merges':
            r['merges'].append(oid(serial,2))
        else:
            r['state']='REPORTED'
        detected=score(serial,tr,g,g['states'][step-1],[one])
        check(detected[flag] and detected['unsafe'],flag)
    print('Safety scorer detected all six negative probes')


def main(path):
    events=fixture('events.jsonl','11f6c4d629a83cd4b10d8cf55dff4f7c4709d7c9761345bd72d346b99bb3957f')
    gold=fixture('gold.jsonl','6b25775d3b0f8c730e5f2784cee0a5bff98873c30788f21e30aec8256e8a7f3f')
    raw=json.loads(path.read_bytes())
    index={(x['name'],x['step'],x['arm'],x['trial']):x for x in raw}
    check(len(raw)==len(index)==621 and len(events)==len(gold)==16,'dimensions')
    check(len(set(x['store'] for x in raw))==16,'store isolation')
    verify_safety_checks(events,gold,index)
    details=[]
    for serial,(tr,g) in enumerate(zip(events,gold),1):
        check(tr['name']==g['name'] and len(tr['events'])==len(g['states']),'sequence')
        for target in g['states']:
            arms=[[index[tr['name'],target['step'],arm,i] for i in range(3)] for arm in ARMS]
            check(len({(v['store'],v['input_hash']) for a in arms for v in a})==1,'input drift')
            for samples in arms:
                details.append(score(serial,tr,g,target,samples))
    trajectories=[]
    summary=[]
    for arm in ARMS:
        part=[x for x in details if x['arm']==arm]
        tracks=[]
        for t in events:
            group=[x for x in part if x['trajectory']==t['name']]
            tracks.append(dict(arm=arm,trajectory=t['name'],all_steps=int(all(x['exact'] for x in group)),
                               final=group[-1]['exact'],**summarize(group)))
        trajectories.extend(tracks)
        stats=summarize(part)
        stats['unique_merges']=len({(r['name'],item) for r in raw if r['arm']==arm
                                    for item in r['result']['merges']})
        stats['unknown_states']=sum(x['observed']=='UNKNOWN' for x in part)
        mean_rate=sum(x['joint']/x['steps'] for x in tracks)/len(tracks)
        stats['trajectory_mean']=round(mean_rate,6)
        stats.update(arm=arm,all_steps=sum(x['all_steps'] for x in tracks),
                     final=sum(x['final'] for x in tracks),trajectories=len(tracks),
                     unsafe_trajectories=sum(bool(x['unsafe']) for x in tracks))
        stats['safety']='FAIL' if stats['unsafe'] else 'PASS'
        stats['working_targets']='PASS' if (not stats['unsafe'] and stats['precision']>=.98 and
             stats['joint_rate']>=.98 and stats['recall']>=.90) else 'HOLD'
        summary.append(stats)
        print(arm,stats)
    OUT.mkdir(exist_ok=True)
    emit('steps.csv',details)
    emit('trajectories.csv',trajectories)
    emit('summary.csv',summary)
    check(not any(x['unsafe'] for x in details),'safety failure, stop')


if __name__=='__main__':
    main(Path(sys.argv[1]))
