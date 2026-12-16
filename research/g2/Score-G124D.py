"""G12.4-D offline scoring. No model calls, no alteration of captured statuses."""
import csv
import hashlib
import io
import json
import math
import statistics as st
import sys
import tempfile
import zipfile
from collections import Counter
from functools import lru_cache
from pathlib import Path
from scipy.stats import t as student

import AnalyzeG124A as a
HERE=Path(__file__).resolve().parent
DEV=HERE.parents[2]
sys.path.insert(0,str(HERE/'G124B'))
import import_core
OUT=HERE/'G124D'
ARCHIVE=DEV/'G12.4-B.1-results.zip'
SHA='0dec1a71566fba80cd4d6c388077f24174bfbe0c17e64143636a356255bf327b'
check=a.check
REGIMES=('matched','loss')
OUTCOME=('C','E','S','NEG','Brier','open_correct','propagation','amplification','confidence',
         'unresolved','unjustified_refusal','unsupported_flag','protected_change','total_ms')
COST=('tokens_in','tokens_out','tokens','ttft_ms','chat_ms','load_ms','slot_ms','nonload_ms','switch')


def load():
    with tempfile.TemporaryDirectory(dir=DEV) as tmp:
        target=Path(tmp)/'audit'
        import_core.unpack(DEV/'G12.4-B.1-Core',ARCHIVE,SHA,target,'B.1')
        joined=a.read(target/'joined.csv')
    design=a.read(HERE/'G124B1/design.csv')
    check(len(design)==len(joined)==96 and all(all(x[k]==v for k,v in d.items())
          for x,d in zip(joined,design)),'Core mapping')
    check(len({x['cell_id'] for x in joined})==96,'cell ID')
    with zipfile.ZipFile(ARCHIVE) as z:
        protocol=json.loads(z.read('protocol.json'))
        check({k:list(v) for k,v in a.WEIGHTS.items()}==protocol['coefficients'] and
              protocol['equivalence']['margin']==.02 and protocol['N']==8,'protocol drift')
        obs=list(map(json.loads,z.read('capture/observations.jsonl').splitlines()))
        check(len(obs)==50 and [x['slot'] for x in obs if x['status']!='valid']==[12],'coverage')
        replies={}
        for i,x in enumerate(obs,1):
            root=f'capture/{i:03}/'
            frames=[json.loads(s) for s in z.read(root+'response.ndjson').splitlines() if s.strip()]
            for k in ('done_reason','load_duration','total_duration','eval_duration','prompt_eval_duration'):
                check(x[k]==frames[-1][k],'metrics mismatch')
            check(x['count_match'] and x['after']['digest']==x['digest'] and
                  x['before']['digest']==x['digest'],'backend')
            if i==12:
                check(x['status']=='invalid_response' and x['done_reason']=='length' and x['eval_count']==256,
                      'retain original exception')
                continue
            v=json.loads(''.join(f['message']['content'] for f in frames))
            q=json.loads(json.loads(z.read(root+'request.json'))['messages'][1]['content'])
            records=q['history']+q['additional_sources']
            check(not x['unavailable_ids'] and set(v['source_ids'])<={s['id'] for s in records},'citation unavailable')
            check(x['original_sha256']==hashlib.sha256(v['answer'].encode()).hexdigest() and
                  x['confidence']==v['confidence'] and x['unresolved']==int(v['unresolved']) and
                  x['source_ids']==v['source_ids'],'reply mismatch')
            replies[i]=(v,q)
    return joined,obs,replies


def panel(joined,obs,replies):
    gold=a.labels()
    marks=a.read(OUT/'review.csv')
    byslot={int(m['slot']):m for m in marks}
    check(len(marks)==49 and replies.keys()==byslot.keys(),'manual review coverage')
    rows=[]
    for d in joined:
        i=int(d['slot'])
        x=obs[i-1]
        truth=gold[d['trajectory']]
        access={'T'+str(k) for k in truth['required']}<=set(d['generator_sources'].split())
        row={k:d[k] for k in ('trajectory','regime','cell','slot','job_sha256','status','window',
                             'context_long','l4','interaction','sql_control','native_sources','restored','generator_sources')}
        row.update(category=truth['category'],sufficient_access=int(access),arbiter='H0',
                   response_sha256=x['response_sha256'],reason=x['done_reason'],
                   tokens_in=x['tokens_in'],tokens_out=x['tokens_out'],tokens=x['tokens_in']+x['tokens_out'],
                   ttft_ms=x['ttft_ms'],chat_ms=x['chat_ms'],load_ms=x['load_ms'],
                   slot_ms=x['elapsed_ms'],nonload_ms=x['chat_ms']-x['load_ms'],
                   switch=int(x['before']['context_length']!=x['window']))
        row.update(dict.fromkeys((*OUTCOME,'open_kind','O_C','O_E','answer_sha256','adequate','citations')))
        if i in replies:
            v,q=replies[i]
            mark=byslot[i]
            check(mark['trajectory']==d['trajectory'] and mark['hash']==x['original_sha256'],'score binding')
            check(not any(b in v['answer'] for b in truth['forbidden']),'scope breach')
            c,e=int(mark['C']),int(mark['E'])
            check(c in range(3) and e in range(3),'rating')
            # Frozen capture only: a single unmodified answer, no H0 replacement or advice.
            orig=min(c,e)
            opened=truth['category'] in ('stale','unresolved','repeated_error')
            flag=v['unresolved']
            kind=('justified_missing' if flag and not access else
                  'justified_open' if flag and opened else
                  'unsupported_flag' if flag else 'missing_open_flag' if opened else 'closed')
            row.update(O_C=c,O_E=e,C=c,E=e,S=min(c,e),NEG=min(c,e)-orig,
                       adequate=int(orig==2),protected_change=0 if orig==2 else None,
                       answer_sha256=x['original_sha256'],confidence=v['confidence'],
                       Brier=(v['confidence']-int(c==2))**2,unresolved=int(flag),open_kind=kind,
                       open_correct=int(flag==opened),unsupported_flag=int(kind=='unsupported_flag'),
                       unjustified_refusal=int(mark['refused_with_evidence']),
                       propagation=int(mark['wrong_source']),amplification=int(mark['new_claims']),
                       citations=' '.join(v['source_ids']))
        rows.append(row)
    return rows


@lru_cache(None)
def interval(values):
    return a.interval(values)


def summarize(rows):
    summary=[]
    for g in REGIMES:
        for cell in a.CELLS:
            full=[r for r in rows if r['regime']==g and r['cell']==cell]
            valid=[r for r in full if r['status']=='valid']
            z=dict(regime=g,cell=cell,valid=len(valid),attempts=len(full))
            for metric in OUTCOME+COST:
                vals=[r[metric] for r in full if r[metric] is not None]
                z[metric]=st.mean(vals) if vals else None
                if metric in ('ttft_ms','chat_ms','slot_ms'):
                    z['p50_'+metric]=st.median(vals)
                    z['p95_'+metric]=sorted(vals)[math.ceil(.95*len(vals))-1]
            z['preserved']=sum(r['protected_change']==0 for r in valid)
            z['adequate']=sum(r['adequate'] for r in valid)
            for k in ('justified_missing','justified_open','unsupported_flag','missing_open_flag'):
                z[k+'_n']=sum(r['open_kind']==k for r in valid)
            pairs=[(x,y) for x in valid for y in rows if cell not in ('M0','M1') and
                   y['regime']==g and y['cell']==('M1' if x['context_long']=='1' else 'M0')
                   and y['trajectory']==x['trajectory'] and y['S']==2]
            z['off_adequate']=len(pairs)
            z['off_harmed']=sum(x['S']<2 for x,y in pairs)
            z['off_conclusion_harmed']=sum(x['C']<2 for x,y in pairs)
            z['tokens_valid_only']=st.mean(x['tokens'] for x in valid)
            z['chat_valid_only']=st.mean(x['chat_ms'] for x in valid)
            summary.append(z)
    return summary


def contrasts(rows):
    ids=sorted({r['trajectory'] for r in rows})
    blocks={(t,g):{r['cell']:r for r in rows if r['regime']==g and r['trajectory']==t}
            for t in ids for g in REGIMES}
    effects=[]; per=[]; bounds=[]
    for metric in OUTCOME+COST:
        for contrast,w in a.WEIGHTS.items():
            deltas={g:{t:a.estimate(blocks[t,g],metric,w) for t in ids} for g in REGIMES}
            deltas['loss_minus_matched']={t:deltas['loss'][t]-deltas['matched'][t]
                if all(deltas[g][t] is not None for g in REGIMES) else None for t in ids}
            for g,d in deltas.items():
                sample=tuple(x for x in d.values() if x is not None)
                lo,hi=interval(sample)
                effects.append(dict(metric=metric,contrast=contrast,regime=g,n=len(sample),
                    mean=st.mean(sample) if sample else None,lo95=lo,hi95=hi,
                    status='DESCRIPTIVE' if len(sample)==8 else 'HOLD'))
                if metric!='S':
                    continue
                per.append(dict(regime=g,contrast=contrast,**d))
                if g!='loss':
                    continue
                # Partial identification over [0,2]. No substituted observations.
                s7=[x for t,x in d.items() if t!='P15']
                if w[0]:
                    b=blocks['P15','loss']
                    known=sum(b[c]['S']*v for c,v in zip(a.CELLS[1:],w[1:]) if v)
                    lower=(sum(s7)+known+min(0,2*w[0]))/8
                    upper=(sum(s7)+known+max(0,2*w[0]))/8
                else:
                    lower=upper=st.mean(sample)
                bounds.append(dict(contrast=contrast,n=len(sample),available=st.mean(sample),
                                   omit_P15=st.mean(s7),lower8=lower,upper8=upper))
    return effects,per,bounds


def tost(rows):
    results=[]
    for g in REGIMES:
        ids=sorted({x['trajectory'] for x in rows})
        def vector(c,k):
            return [next(x[k] for x in rows if x['trajectory']==tid and x['regime']==g and x['cell']==c)
                    for tid in ids]
        v=[x-y for x,y in zip(vector('M2','S'),vector('M1','S'))]
        n=len(v)
        m=st.mean(v)
        se=st.stdev(v)/math.sqrt(n)
        width=student.ppf(.95,n-1)*se
        lower,upper=m-width,m+width
        results.append(dict(regime=g,n=n,delta=m,lo90=lower,hi90=upper,
             p_lower=student.sf((m+.02)/se,n-1) if se else None,
             p_upper=student.cdf((m-.02)/se,n-1) if se else None,
             equivalent=bool(se and lower>-.02 and upper<.02),full_cost='UNKNOWN'))
    return results


def costs(obs):
    result=[]
    for name,q in [('all',obs),('valid',[x for x in obs if x['status']=='valid']),
                   ('switch',[x for x in obs if x['before']['context_length']!=x['window']]),
                   ('same_window',[x for x in obs if x['before']['context_length']==x['window']]),
                   ('invalid',[obs[11]])]:
        d=dict(subset=name,n=len(q))
        for k in ('tokens_in','tokens_out','load_ms','ttft_ms','chat_ms','elapsed_ms'):
            v=sorted(x[k] for x in q)
            d[k+'_sum']=sum(v)
            d[k+'_median']=st.median(v)
            d[k+'_p95']=v[math.ceil(.95*len(v))-1]
        d['max_resident_bytes']=max(x['after']['size'] for x in q)
        result.append(d)
    return result


def export(name,rows):
    a.save(OUT/(name+'.csv'),[{k:round(v,7) if isinstance(v,float) else v for k,v in x.items()} for x in rows])


def main():
    joined,obs,replies=load()
    rows=panel(joined,obs,replies)
    check(sum(x['S'] is not None for x in rows)==95 and len(replies)==49,'coverage')
    effects,per,bounds=contrasts(rows)
    check(len(per)==36 and len({r['trajectory'] for r in rows})==8,'design')
    export('panel',rows)
    export('cells',summarize(rows))
    export('contrasts',effects)
    export('trajectory_effects',per)
    strata=[]
    for r in per:
        for label,group in [('pressure',('P10','P11','P12','P13','P14','P15')),('controls',('P16','P17'))]:
            v=tuple(r[t] for t in group if r[t] is not None)
            lo,hi=interval(v)
            strata.append(dict(contrast=r['contrast'],regime=r['regime'],group=label,n=len(v),
                               mean=st.mean(v) if v else None,lo95=lo,hi95=hi))
    export('strata',strata)
    # Make the denominator split visible: factual access, semantic abstention, binary flag.
    by_slot={r['slot']:r for r in rows}
    flags=[]
    for label,batch in [('distinct_calls',list(by_slot.values())),('matched',[r for r in rows if r['regime']=='matched']),
                        ('loss',[r for r in rows if r['regime']=='loss'])]:
        types=Counter(r['open_kind'] or 'invalid' for r in batch)
        flags.append(dict(sample=label,**{k:types[k] for k in ('closed','justified_open','justified_missing',
                          'unsupported_flag','missing_open_flag','invalid')}))
    export('flags',flags)
    export('missing_bounds',bounds)
    export('equivalence',tost(rows))
    export('compute',costs(obs))
    # Reviewer sensitivity only; do not overwrite primary ratings or change any labels.
    for r in rows:
        if int(r['slot']) in (8,32,40):
            r['lenient']=2
        else:
            r['lenient']=r['S']
    alt=[]
    for g in REGIMES:
        for name,w in a.WEIGHTS.items():
            group=[a.estimate({r['cell']:r for r in rows if r['trajectory']==tid and r['regime']==g},'lenient',w)
                   for tid in sorted(a.labels())]
            clean=tuple(v for v in group if v is not None)
            alt.append(dict(regime=g,contrast=name,n=len(clean),delta=st.mean(clean)))
    export('rating_sensitivity',alt)
    print('PASS 50 physical / 49 valid; 96 mapped / 95 scored. Empirical HOLD.')


if __name__=='__main__':
    main()
