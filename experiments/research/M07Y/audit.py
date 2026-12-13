"""M07.Y paired descriptive readout. Run offline from the checkout root."""
from pathlib import Path
import csv,collections,statistics,json
here=Path(__file__).parent
rows=list(csv.DictReader((here/'M07Y.csv').open(encoding='utf-8-sig')))
items=json.loads(Path('experiments/research/M07B-development.json').read_text(encoding='utf-8-sig'))['items']
truth={x['id']:x for x in items}
def rate(x,n):return round(x/n,4) if n else None
def group(r):
 if r['warrant']=='BOUND_PROVISIONAL':
  assert r['validity']=='VALID' and r['label']=='DEFECT' and r['decision'] in ('OBSERVED','INHIBITED')
  return 'TP' if r['truth']=='DEFECT' else 'FP'
 if r['decision']=='RETAIN':
  assert r['label']=='CLEAR' and r['validity']=='VALID'
  return 'FN' if r['truth']=='DEFECT' else 'TN'
 assert r['decision']=='ABSTAIN'
 return 'AB'
assert len(rows)==len(set((r['arm'],r['id'],r['stage']) for r in rows))<=96
for r in rows:
 assert r['seed']=='131' and r['truth']==truth[r['id']][r['stage'].lower()]
 assert group(r)==r['state']
 if r['fresh']=='False':assert r['arm']=='C1' and r['stage']=='PRE'
for stage in ('PRE','POST'):
 arms=[]
 for arm in ('C1','CG'):
  z={r['id']:r for r in rows if r['stage']==stage and r['arm']==arm}
  arms.append(z)
  counts=collections.Counter(r['state'] for r in z.values())
  tp,fp,fn,tn,ab=[counts[k] for k in ('TP','FP','FN','TN','AB')]
  pos=sum(r['truth']=='DEFECT' for r in z.values())
  raw=sum(r['label']=='DEFECT' for r in z.values())
  print(stage,arm,len(z),pos,dict(counts),'strict,conditional,specificity,coverage,binding',rate(tp,pos),rate(tp,tp+fn),rate(tn,tn+fp),rate(len(z)-ab,len(z)),rate(tp+fp,raw))
  print('raw by truth',dict(collections.Counter((r['truth'],r['label']) for r in z.values())))
 x,y=arms
 print('paired',dict(collections.Counter((x[i]['state'],y[i]['state']) for i in x.keys()&y.keys())))
for arm in ('C1','CG'):
 a=[r for r in rows if r['arm']==arm]
 assert len(a)%2==0
 for n in range(2,len(a)+1,2):
  pair=a[n-2:n]
  assert pair[0]['id']==pair[1]['id'] and [r['stage'] for r in pair]==['PRE','POST']
  if n==2:bad=0
  bad+=any(r['finish']!='stop' for r in pair) or sum(float(r['wall']) for r in pair)>120
  if n>=40 and bad/(n//2)>.05:assert n==len(a)
 assert len(a)==48 or (len(a)>=40 and bad/(len(a)//2)>.05)
 print(arm,'incomplete pairs',bad)
 for stage in ('PRE','POST','both'):
  z=[r for r in a if r['fresh']=='True' and stage in (r['stage'],'both')]
  print(stage,len(z),'fresh median',round(statistics.median(float(r['wall']) for r in z),3),'totals',*[round(sum(float(r[k]) for r in z),3) for k in ('wall','input','output','load','prefill','decode')])