"""Recompute the counterfactual distribution from E1 candidate scores, not its stored deltas."""
import csv
from collections import Counter
from pathlib import Path

here=Path(__file__).resolve().parent
def read(name):
    with (here/'E1'/name).open(encoding='utf8',newline='') as f:
        return [r for r in csv.DictReader(f) if r['deck']=='1']

rows=read('families.csv')
result=[]
for s in read('endpoints.csv'):
    arm=s['arm']
    if s['group']!='ALL' or arm in ('AR1','AR0-AUTH','PROMPT_ONLY-AUTH'):
        continue
    batch=[r for r in rows if r['arm']==arm and r['reference']==s['reference']]
    assert len(batch)==len({r['family'] for r in batch})==36
    counts=Counter()
    for r in batch:
        if r['preference']=='UNKNOWN':
            assert r['cf_delta']=='UNKNOWN' and (r['status']=='invalid_response' or r['route']=='deterministic')
            continue
        def score(side):
            return min(int(r[k+'_'+side]) for k in ('C','E'))
        change=score('R')-score('O') if r['preference']=='R' else 0
        assert change==int(r['cf_delta'])
        counts[change]+=1
    n=sum(counts.values())
    total=sum(k*v for k,v in counts.items())
    wins=counts[1]+counts[2]
    losses=counts[-1]+counts[-2]
    assert (wins,losses,n)==tuple(int(s[k]) for k in ('cf_wins','cf_losses','cf_n'))
    assert abs(total/n-float(s['cf_NEG']))<1e-6
    result.append(dict(reference=s['reference'],arm=arm,n=n,invalid=sum(r['status']=='invalid_response' for r in batch),
        deterministic=sum(r['route']=='deterministic' for r in batch),unchanged_skip=sum(r['status']=='skipped' for r in batch),
        plus2=counts[2],plus1=counts[1],zero=counts[0],minus1=counts[-1],minus2=counts[-2],
        wins=wins,losses=losses,points=total,NEG=round(total/n,6)))
assert len(result)==12
with (here/'E2'/'latent.csv').open('w',encoding='utf8',newline='') as f:
    writer=csv.DictWriter(f,result[0],lineterminator='\n')
    writer.writeheader()
    writer.writerows(result)
