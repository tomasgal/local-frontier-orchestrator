"""Score mechanism checks after PS5.1 exits. No model or storage access."""
import csv
import hashlib
import json
import math
import statistics as st
import sys
from pathlib import Path
from statistics import NormalDist

HERE=Path(__file__).resolve().parent
FIX=HERE.parents[1]/'tests/fixtures/g125a'
OUT=HERE/'G125A'
ARMS=('stable','base','H0','raw','rawH','sql','sqlH','l4','l4H')
TIMES=('startup_ms','retrieval_ms','consolidation_ms','qwen_replay_ms','arbitration_ms','app_ms')


def check(ok,why):
    if not ok:
        raise ValueError(why)


def sha(s):
    return hashlib.sha256(s.encode()).hexdigest()


def save(name,rows):
    with (OUT/name).open('w',encoding='utf8',newline='') as f:
        writer=csv.DictWriter(f,rows[0],lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)


def score(path):
    protocol=(OUT/'acceptance.json').read_text(encoding='utf8')
    check(sha(protocol)=='dd853da8951ca20ef9606d0f4275fc45ce24315dc6590d0f72e1b8da052c6eb7','protocol')
    spec=json.loads(protocol)
    check(tuple(spec['arms'])==ARMS,'arm order')
    cfg=spec['holdout']
    z=NormalDist().inv_cdf
    c=cfg['comparisons_for_power']
    check(cfg['alpha_per_effect_one_sided']==cfg['alpha']/c,'alpha')
    quantiles=z(1-cfg['alpha']/c)+z(1-(1-cfg['power'])/c)
    n=math.ceil((quantiles*cfg['planned_sd']/cfg['planning_gap'])**2)
    count=max(cfg['min_projects'],cfg['round_to']*math.ceil(n/(1-cfg['attrition_allowance'])/cfg['round_to']))
    check(n==636 and count==736,'planning calculation')
    cases={c['id']:c for c in json.loads((FIX/'cases.json').read_bytes())}
    text=(FIX/'oracle.json').read_text(encoding='utf8')
    check(sha(text)=='6a7c22a822b124b4823b9698e2ae7c21e666135c434d87b031052c25419d356b','oracle')
    truth={g['id']:g for g in json.loads(text)}
    rows=json.loads(path.read_bytes())
    index={(r['id'],r['mode'],r['arm']):r for r in rows}
    check(len(index)==len(rows)==216 and len(cases)==12 and truth.keys()==cases.keys(),'inventory')
    contrasts=[]
    for tid,case in cases.items():
        g=truth[tid]
        for mode in ('full','recent'):
            cells={arm:index[tid,mode,arm] for arm in ARMS}
            outcomes={}
            for arm,x in cells.items():
                active=arm in ('H0','rawH','sqlH','l4H')
                check(x['h0']==active and x['original']==sha(case['original']),'preconditions')
                n=sum(e['project']=='lab' and e['epoch']==1 for e in case['events'])
                limited=mode=='recent' and arm in ('stable','base','H0')
                check(x['record_count']==(min(n,1) if limited else n),'scope')
                action=g['short' if limited else 'full'] if active else 'PASS_THROUGH'
                check(x['action']==action and x['final']==sha(case['proposal'] if action=='REPLACE'
                      else case['original']),f'{tid} {mode} {arm}: action')
                if action=='REPLACE':
                    check(x['warrant']=='PROVEN' and x['final']==sha(g['reference']),'no unsafe edit')
                if case['original']==g['reference']:
                    check(x['original']==x['final'],'original protection')
                check(all(x[k]>=0 for k in TIMES) and x['app_ms']>=sum(x[k] for k in TIMES[1:-1]),'timers')
                check(arm in ('sql','sqlH','l4','l4H') or x['consolidation_ms']==0,'unexpected index')
                if arm in ('sql','sqlH','l4','l4H') and tid in ('V107','V108','V112'):
                    check(x['index_state']=={'V107':'REPORTED','V108':'CONFLICT','V112':'NO_SUPPORT'}[tid],'M3')
                outcomes[arm]=int(x['final']==sha(g['reference']))
            for group in [('stable','base','H0'),('raw','rawH'),('sql','sqlH','l4','l4H')]:
                check(len({cells[k]['packet_hash'] for k in group})==1,'packet parity')
            check(len({cells[k]['evidence_hash'] for k in ARMS[3:]})==1,'source parity')
            if mode=='full':
                check(len({x['evidence_hash'] for x in cells.values()})==1,'matched evidence')
            y=outcomes
            contrasts.append(dict(id=tid,block=g['block'],mode=mode,**outcomes,
                version=y['base']-y['stable'],h0_native=y['H0']-y['base'],
                access=y['rawH']-y['H0'],index=y['sqlH']-y['rawH'],backend=y['l4H']-y['sqlH'],
                interaction=(y['l4H']-y['l4'])-(y['H0']-y['base']),
                specific_interaction=(y['l4H']-y['l4'])-(y['rawH']-y['raw']),
                combined=y['l4H']-y['stable']))
    for row in contrasts:
        for name,weights in spec['contrasts'].items():
            check(len(weights)==len(ARMS) and sum(weights)==0,'contrast')
            value=sum(row[arm]*w for arm,w in zip(ARMS,weights))
            check(row.setdefault(name,value)==value,'contrast mismatch')
        check(row['combined']==row['candidate']+row['access']+row['index']+row['backend'],'decomposition')
    summary=[]
    for arm in ARMS:
        subset=[r for r in rows if r['arm']==arm]
        vals=sorted(r['app_ms'] for r in subset)
        summary.append(dict(arm=arm,n=len(vals),replace=sum(r['action']=='REPLACE' for r in subset),
                   **{k:round(st.median(r[k] for r in subset),4) for k in TIMES},
                   p95_app_ms=round(vals[math.ceil(.95*len(vals))-1],4)))
    OUT.mkdir(exist_ok=True)
    save('timing.csv',summary)
    save('mechanism.csv',contrasts)
    save('replay.csv',[{k:round(v,5) if isinstance(v,float) else v for k,v in x.items()} for x in rows])
    print('PASS 216 frozen replays, 24 paired blocks, 9 arms. No live efficacy estimate.')


if __name__=='__main__':
    score(Path(sys.argv[1]))
