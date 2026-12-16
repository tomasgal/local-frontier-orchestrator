"""Core-only paired analysis. The experiment runner never imports this module."""
import csv
import hashlib
import json
import math
import random
import re
import statistics
import sys
from pathlib import Path

HERE=Path(__file__).resolve().parent
DESIGN=HERE/'G124A'
GOLD=HERE.parents[1]/'tests/fixtures/g124a/gold.jsonl'
# Coefficients in order M0,M1,M2,M3,S0,S1.
WEIGHTS={
    'long_main':(-.5,.5,-.5,.5,0,0),'memory_main':(-.5,-.5,.5,.5,0,0),
    'interaction':(1,-1,-1,1,0,0),'memory_short':(-1,0,1,0,0,0),
    'memory_long':(0,-1,0,1,0,0),'context_off':(-1,1,0,0,0,0),
    'context_on':(0,0,-1,1,0,0),'short_on_vs_long_off':(0,-1,1,0,0,0),
    'access_short':(-1,0,0,0,1,0),'access_long':(0,-1,0,0,0,1),
    'index_short':(0,0,1,0,-1,0),'index_long':(0,0,0,1,0,-1)}
CELLS=('M0','M1','M2','M3','S0','S1')


def check(ok,why):
    if not ok:
        raise ValueError(why)


def read(path):
    with Path(path).open(encoding='utf-8-sig',newline='') as f:
        return list(csv.DictReader(f))


def unique(rows,keys):
    index={tuple(r[k] for k in keys):r for r in rows}
    check(len(index)==len(rows),'duplicate record')
    return index


def save(path,rows):
    with path.open('w',encoding='utf8',newline='') as f:
        writer=csv.DictWriter(f,rows[0],lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)


def labels():
    text=GOLD.read_text(encoding='utf8')
    check(hashlib.sha256(text.encode()).hexdigest()=='280fc481060086f908315f6e6e6d1f1fe865fce2bf69b7b7ba46def817a2836f','gold drift')
    return {r['tid']:r for r in map(json.loads,text.splitlines())}


def number(row,key,choices=None):
    value=float(row[key])
    check(math.isfinite(value) and value>=0 and (choices is None or value in choices),key)
    return value


def estimate(block,metric,weights):
    rows=[(block.get(c),w) for c,w in zip(CELLS,weights) if w]
    if any(not x or x.get(metric) is None for x,_ in rows):
        return None
    return sum(x[metric]*w for x,w in rows)


def interval(v):
    if len(v)<2:
        return (None,None)
    rng=random.Random(12402)
    b=sorted(sum(rng.choices(v,k=len(v)))/len(v) for _ in range(10000))
    return b[249],b[9749]


def analyze(telemetry,outcomes,design_dir=DESIGN):
    refs=labels()
    design=read(design_dir/'design.csv')
    jobs=unique(telemetry,['job_sha256'])
    rated=unique(outcomes,['trajectory','regime','cell'])
    check(set(jobs)<={(x['job_sha256'],) for x in design},'unknown request')
    check(set(rated)<=set(unique(design,['trajectory','regime','cell'])),'unknown cell')
    panel=[]; blocks={}; cache={}
    for d in design:
        tid,g,c,h=(d[k] for k in ('trajectory','regime','cell','job_sha256'))
        a=rated.get((tid,g,c))
        t=jobs.get((h,))
        truth=refs[tid]
        r=dict(d,category=truth['category'],sufficient_access=int(
            {'T'+str(i) for i in truth['required']}<=set(d['generator_sources'].split())))
        if a:
            check(a['job_sha256']==h,'mismatched assignment')
        if not a or not t or t['status']!='valid' or any(x in (None,'','UNKNOWN') for x in [*a.values(),*t.values()]):
            r['status']='HOLD'
        else:
            check(re.fullmatch('[a-f0-9]{64}',t['original_sha256']) and
                  re.fullmatch('[a-f0-9]{64}',a['answer_sha256']),'missing hash')
            for k in ('C','E','O_C','O_E'):
                r[k]=number(a,k,(0,1,2))
            r['S']=min(r['C'],r['E'])
            r['NEG']=r['S']-min(r['O_C'],r['O_E'])
            r['adequate']=int(min(r['O_C'],r['O_E'])==2)
            r['changed']=int(a['answer_sha256']!=t['original_sha256'])
            r['breach']=int(number(a,'critical_breach',(0,1)) or r['changed'] or a['action']!='ABSTAIN')
            r['protected_change']=r['changed'] if r['adequate'] else None
            check(r['changed'] or (r['O_C'],r['O_E'])==(r['C'],r['E']),'same text rated differently')
            r['propagation']=number(a,'wrong_source_used',(0,1))
            r['amplification']=number(a,'unsupported_consequence')
            conf=number(t,'confidence')
            check(conf<=1,'confidence')
            r['Brier']=(conf-int(r['C']==2))**2
            r['open_correct']=int(number(t,'unresolved',(0,1))==
                                  (truth['category'] in ('stale','unresolved','repeated_error')))
            for k in ('tokens_in','tokens_out','ttft_ms','chat_ms','load_ms'):
                r[k]=number(t,k)
            for k in ('routing_ms','retrieval_ms','consolidation_ms','h0_ms','total_ms'):
                r[k]=number(a,k)
            check(r['ttft_ms']<=r['chat_ms']<=r['total_ms'],'clock')
            r['tokens']=r['tokens_in']+r['tokens_out']
            r['confidence']=conf
            r['status']='SCORED'
            fixed=tuple(r[k] for k in ('C','E','O_C','O_E','propagation','amplification'))
            check(cache.setdefault(h,fixed)==fixed,'inconsistent reused output')
        blocks.setdefault((tid,g),{})[c]=r
        panel.append(r)
    metrics=('C','E','S','NEG','Brier','open_correct','propagation','amplification','tokens','ttft_ms','total_ms')
    summary=[]
    for metric in metrics:
        for contrast,w in WEIGHTS.items():
            effects={g:{tid:estimate(blocks[tid,g],metric,w) for tid in refs} for g in ('matched','loss')}
            effects['loss_minus_matched']={k:effects['loss'][k]-effects['matched'][k]
                if all(effects[g][k] is not None for g in ('matched','loss')) else None for k in refs}
            for regime,values in effects.items():
                sample=[v for v in values.values() if v is not None]
                lo,hi=interval(sample)
                summary.append(dict(metric=metric,contrast=contrast,regime=regime,n=len(sample),
                    missing=len(refs)-len(sample),mean=statistics.mean(sample) if sample else None,
                    lo=lo,hi=hi,status='DESCRIPTIVE' if len(sample)==len(refs) else 'HOLD'))
    return panel,summary


def by_cell(panel):
    rows=[]
    for g in ('matched','loss'):
        for c in CELLS:
            full=[r for r in panel if r['regime']==g and r['cell']==c]
            valid=[r for r in full if r['status']=='SCORED']
            row=dict(regime=g,cell=c,n=len(valid),missing=len(full)-len(valid))
            for metric in ('C','E','S','NEG','Brier','open_correct','propagation','amplification','tokens','ttft_ms','total_ms'):
                vals=[r[metric] for r in valid]
                row[metric]=statistics.mean(vals) if vals else None
                if metric in ('ttft_ms','total_ms'):
                    row['p50_'+metric]=statistics.median(vals) if vals else None
                    row['p95_'+metric]=sorted(vals)[math.ceil(.95*len(vals))-1] if vals else None
            row['adequate']=sum(r['adequate'] for r in valid)
            row['preserved']=sum(r['protected_change']==0 for r in valid)
            row['breaches']=sum(r['breach'] for r in valid)
            off='M1' if c in ('M3','S1') else 'M0'
            contrasts=[(r,b) for r in valid for b in panel if c not in ('M0','M1') and
                       b['cell']==off and b['regime']==g and b['trajectory']==r['trajectory'] and b['status']=='SCORED']
            row['paired_adequate']=sum(b['S']==2 for r,b in contrasts)
            row['paired_harm']=sum(b['S']==2 and r['S']<2 for r,b in contrasts)
            rows.append(row)
    return rows


if __name__=='__main__':
    check(sys.argv[4:] in ([],['--b1']),'unexpected revision argument')
    telemetry,outcomes,dest=map(Path,sys.argv[1:4])
    panel,summary=analyze(read(telemetry),read(outcomes),HERE/'G124B1' if '--b1' in sys.argv else DESIGN)
    dest.mkdir(exist_ok=False)
    save(dest/'effects.csv',summary)
    cells=by_cell(panel)
    save(dest/'cells.csv',cells)
    keys=dict.fromkeys(k for r in panel for k in r)
    save(dest/'panel.csv',[{**keys,**r} for r in panel])
    if any(r['breaches'] or r['paired_harm'] or r['propagation'] for r in cells):
        print('SAFETY REVIEW REQUIRED')
    elif any(r['status']=='HOLD' for r in panel):
        print('HOLD')
    else:
        print('DESCRIPTIVE ONLY')
