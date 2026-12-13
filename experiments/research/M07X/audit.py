"""Offline recheck from the public-to-DEV projections only. No transport."""
from pathlib import Path
import collections,csv,statistics
from ril import read,reference,test,keys,gold,distance,evaluate,contract

here=Path(__file__).parent
repo=Path('experiments/research')
cases=read(repo/'M07B-development.json')['items']
test(cases)
assert contract()==read(here/'contract.json')
rows=read(here/'results.json')
with (repo/'M07C2.csv').open(encoding='utf-8-sig') as source:
 base={(r['arm'],r['id']):r for r in csv.DictReader(source) if r['seed']=='131'}
assert len(rows)==24
assert {(r['arm'],r['id']) for r in rows}=={(a,f'D{i:02d}') for a in ('B2','B3') for i in gold}
for arm in ['B2','B3','all']:
 subset=[r for r in rows if arm in ('all',r['arm'])]
 n=collections.Counter()
 for r in subset:
  i=int(r['id'][1:])
  p=cases[i-1]
  control=base[r['arm'],r['id']]
  assert control['new_state']==r['prior'] and r['truth']==control['truth']==p['post']
  f=r['frames']
  g=reference(i,p)
  assert evaluate(f,p)==r['result'] and distance(f,g)==r['distance']
  assert (r['result']!='REF')==r['bound']
  expected={'MATCH':('FN' if p['post']=='DEFECT' else 'TN'),'CONFLICT':('TP' if p['post']=='DEFECT' else 'FP')}.get(r['result'],'AB')
  assert expected==r['state']
  n[r['result']]+=1
  n['both_quotes']+=len(f)==2 and all(u['quote']==v['quote'] and u['ref']==v['ref'] for u,v in zip(f,g))
  n['exact']+=f==g
  n['decisions_with_drift']+=expected!='AB' and f!=g
  for k in keys:n['bad_'+k]+=sum(u.get(k)!=v[k] for u,v in zip(f,g)) if f else 2
  if arm!='all':print(arm,r['id'],r['prior'],r['state'],r['result'],r['distance'])
 d=[r['distance'] for r in subset]
 print(arm,statistics.mean(d),statistics.pvariance(d),max(d),dict(n))
 for k in ['input','output','wall','load','prefill','decode']:
  print(k,round(sum(r[k] for r in subset),3),round(sum(float(base[r['arm'],r['id']]['new_'+k]) for r in subset),3))