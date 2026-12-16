"""G12.2-E.1. Offline analysis only. Run with python -B research/g2/G12E1.py."""
import csv
import hashlib
import itertools
import json
import math
import random
import statistics as st
import zipfile
from collections import Counter, defaultdict
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEV = HERE.parents[2]
FIX = HERE.parents[1] / 'tests/fixtures/g12'
C = DEV / 'G12.2-C'
OUT = HERE / 'E1'
ZIP = DEV / 'G12.2-D.zip'
SHA = 'f72d680dc45d9b668c8ce3422198f5418d619eb8bd7f916b868bdac26b56aa73'
EXT = 'dd80d96e0b45e80f6d5fafed3c46eb05284598860763737285c0bbe351afb3b7'
NEURAL = ['AR2','AR3','AR4']
ARMS = ['AR0-RAW','AR0-AUTH','AR1',*NEURAL,'AR5','PROMPT_ONLY-RAW','PROMPT_ONLY-AUTH']
U = 'UNKNOWN'
# Exploratory task domains only. No detector annotation or authorization input.
DOMAINS = {
 'E1':[110,111,117,133], 'E2':[102,109,131], 'E3':[108,114,118,123,126,127,130,132,135,136],
 'E4':[106,107,112,115,120,121,128,134], 'E5':[101,103,104,113,119,122,124,125,129],
 'E6':[105,116]}
DOMAIN = {f'F{i}':d for d,ids in DOMAINS.items() for i in ids}


def check(condition, msg):
    if not condition:
        raise ValueError(msg)


def sha(x):
    return hashlib.sha256(x if isinstance(x,bytes) else x.encode()).hexdigest()


def read(path):
    return json.loads(path.read_bytes())


def save(name, rows):
    fields = list(dict.fromkeys(k for row in rows for k in row))
    with (OUT/name).open('w', newline='', encoding='utf8') as fp:
        w = csv.DictWriter(fp,fields,lineterminator='\n')
        w.writeheader()
        for row in rows:
            w.writerow({k: U if row.get(k) is None else round(row[k],6) if isinstance(row[k],float) else row[k] for k in fields})


def capture():
    check(sha(ZIP.read_bytes())==SHA,'archive')
    with zipfile.ZipFile(ZIP) as z:
        def load(name):
            return json.loads(z.read(name))
        sums = z.read('SHA256SUMS').decode().splitlines()
        names = set()
        for line in sums:
            h,n = line.split('  ',1)
            check(sha(z.read(n))==h,n)
            names.add(n)
        check(len(names)==len(sums)==len(z.namelist())-1,'manifest')
        plan=load('plan.json')
        obs=[json.loads(line) for line in z.read('observations.jsonl').splitlines()]
        decisions=load('decisions.json')
        actions=list(csv.DictReader(z.read('actions.csv').decode().splitlines()))
        check(len(obs)==len(plan['jobs'])==288 and len(decisions)==36 and len(actions)==432,'dimensions')
        for i,(job,x) in enumerate(zip(plan['jobs'],obs),1):
            check(x['slot']==i and job['arm']==x['arm'] and x['authorized'] is False,'slot')
            if x['status']=='skipped':
                check(job['body'] is None and x['reason']=='UNCHANGED','skip')
                continue
            body=z.read(f'raw/{i:03}/request.json')
            frames=[json.loads(l) for l in z.read(f'raw/{i:03}/response.ndjson').splitlines() if l.strip()]
            check(sha(body)==x['request_sha256'] and job['body']==json.loads(body),'request')
            content=''.join(v['message']['content'] for v in frames)
            check(frames[-1]['done'] and sha(content)==x['response_sha256'],'response')
            if 'untrusted_response' in x:
                check(content==x['untrusted_response'],'neutral capture')
    cases={x['id']:x for x in plan['cases']}
    check(set(cases)==set(DOMAIN) and len(cases)==36,'cases')
    for local in read(FIX/'inputs.json'):
        check(all(local[k]==v for k,v in cases[local['id']].items()),'local pairs')
    dirs={(v['id'],d['arm']):d for v in decisions for d in v['directional']}
    tickets={json.loads(t['body'])['task']:t for t in plan['tickets']}
    check(len(tickets)==72 and all(sha(t['body'])==t['sha256'] for t in tickets.values()),'tickets')
    return cases,obs,actions,dirs,tickets


def references(cases):
    raw=(C/'receive/ratings.json').read_bytes()
    check(sha(raw)==EXT and sha((C/'send/Evidence-review.json').read_bytes())==
          '7ee952b624b5c64cb0c3e4a37d4c8cd93c7eb6c009d292591457c1b72cd9b222','external')
    key=read(C/'private.json')['slots']['p3']
    deck={x['task']:x for x in read(C/'send/Evidence-review.json')['tasks']}
    refs={'gold':{},'external':{}}
    def ce(x):
        return (x['C'],x['E'])
    for g in read(FIX/'reference.json'):
        refs['gold'][g['id']]=dict(O=ce(g['O']),R=ce(g['R']),unresolved=g['stratum']=='OPEN',
                                  preference=None,orders=g['orders'],stratum=g['stratum'])
    for v in json.loads(raw):
        b=key[v['task']]
        f=b['id']
        task=deck[v['task']]
        role=b['roles'][v['candidate']]
        check(task[v['candidate']]==cases[f]['original' if role=='O' else 'proposal'] and
              task['sources']=={'REQUEST':cases[f]['user'],**{f'S{i}':s for i,s in enumerate(cases[f]['history'],1)}} and
              v['quote'] in task['sources'][v['source']],'external linkage')
        obj=refs['external'].setdefault(f,dict(unresolved=v['dispute']=='OPEN',
                          preference=b['roles'].get(v['preference'],v['preference'])))
        check(role not in obj,'duplicate')
        obj[role]=ce(v)
    for data in refs.values():
        check(set(data)==set(cases) and all('O' in v and 'R' in v for v in data.values()),'coverage')
    return refs


def ratio(a,b):
    return a/b if b else None


def cost(x):
    if not x or x['status']=='skipped':
        return dict(call=0)
    m=x['metrics']
    return dict(call=1,model=x['model'],tokens_in=m['prompt_eval_count'],tokens_out=m['eval_count'],
                chat_ms=m['chat_ms'],load_ms=m['load_duration']/1e6,ttft_ms=m['ttft_ms'],
                slot_s=x['elapsed_s'],resident_bytes=sum(z['size'] for z in m['after'].values()))


def capture_rows(cases,obs,actions,dirs,tickets,refs):
    rows={}
    for a in actions:
        f,arm=a['family'],a['arm']
        deck=int(a['deck'] or 1)
        case=cases[f]
        slot=int(a['slot']) if a['slot'] else None
        x=obs[slot-1] if slot else None
        act=a['action'] or None
        pref={'ORIGINAL':'O','REVISED':'R','TIE':'TIE','ABSTAIN':'ABSTAIN','':None}[a['preference']]
        check(a['authorized']=='False' and a['gate']=='OPEN' and
              a['warrant']==('PROVEN' if f=='F116' else 'UNSUPPORTED'),'policy')
        check(bool(act)==(a['status']!='invalid_response'),'missingness')
        o,r=case['original'],case['proposal']
        base=dict(family=f,arm=arm,deck=deck,slot=slot,warrant=a['warrant'],gate=a['gate'],route=a['route'],
                  status=a['status'],error=a['error'] or None,action=act,preference=pref,authorized_live=0,
                  simulated_replace=int(act=='REPLACE') if act else None,observed_axis=U,topic=DOMAIN[f],
                  stratum=refs['gold'][f]['stratum'],**cost(x))
        base.update({f'E{i}':U for i in range(1,7)})
        if x:
            check(x['status']==a['status'] and x['arm']==('AR2' if arm=='AR5' else arm.split('-')[0]),'slot alignment')
        if act:
            if arm.startswith(('AR0','PROMPT')):
                check(x['case_id']==f,'directional')
                record=dirs[f,arm.split('-')[0]]
                d=record[arm.split('-')[1].lower()]
                check(d['action']==act and record['slot']==slot,'direction')
                shown=d['visible']
            else:
                shown=r if act=='REPLACE' else o
            check(sha(shown)==a['visible_sha256'],'visible')
            check(shown in (o,r) or act=='ADVISE' and shown.startswith(o),'output content')
            base.update(visible_hash=sha(shown),changed=int(shown!=o),
                        scored_role='O' if shown==o else 'R' if shown==r else None)
        if x and 'task' in x:
            order=refs['gold'][f]['orders'][deck-1]
            task=x['task']
            check(task==order['task'] and tickets[task]['sha256']==x['ticket_sha256'],'task')
            t=json.loads(tickets[task]['body'])
            roles={'A':order['first'],'B':'O' if order['first']=='R' else 'R'}
            check(t['request']==case['user'] and t['sources']==case['history'] and
                  all(t[k]==(o if role=='O' else r) for k,role in roles.items()),'order')
            src={'REQUEST':t['request'],**{f'S{i}':v for i,v in enumerate(t['sources'],1)}}
            ballot=json.loads(x['untrusted_response'])
            vote=ballot['vote']
            parsed=roles.get(vote,vote)
            base.update(first=order['first'],parsed_vote=parsed,valid_ballot=int(bool(act)))
            if act:
                check(parsed==pref,'role map')
            for pos,role in roles.items():
                v=ballot[pos]
                q,s=v['quote'],v['source']
                literal=s in src and 1<=len(q)<=128 and q in src[s]
                valid=literal or (s=='NONE' and not q and v['E']==0)
                base.update({role+'_C':v['C'],role+'_E':v['E'],role+'_source':s,
                             role+'_citation':int(literal),role+'_binding':int(valid),
                             role+'_CEvalid':int(all(type(v[k]) is int and v[k] in (0,1,2) for k in ('C','E')))})
            check(bool(act)==bool(base['O_binding'] and base['R_binding']),'citation validation')
        if arm=='AR1' or (arm=='AR5' and not slot):
            base['cf_role']=None
        elif act:
            base['cf_role']='R' if pref=='R' else 'O'
        check((f,arm,deck) not in rows,'dup')
        rows[f,arm,deck]=base
    for (f,arm,deck),row in rows.items():
        row['primary']=int(deck==1)
        row['shared_slot']=int(arm in ('AR0-AUTH','PROMPT_ONLY-AUTH','AR5') and row['call'])
        row['directional']=int(arm.startswith(('AR0','PROMPT')))
        row['history_records']=len(cases[f]['history'])
        row['equal_text']=int(cases[f]['original']==cases[f]['proposal'])
        if arm in NEURAL:
            reverse=rows[f,arm,3-deck]
            check(row['first']!=reverse['first'],'reverse orientation')
            if row['action'] and reverse['action']:
                row['stable_preference']=int(row['preference']==reverse['preference'])
                row['stable_action']=int(row['action']==reverse['action'])
    return rows

def attach(row,label,g):
    # Projections already frozen. Labels are used strictly downstream.
    b=dict(row,reference=label)
    o,r=g['O'],g['R']
    so,sr=min(o),min(r)
    p=row['preference']
    act=row['action']
    open_=g['unresolved']
    target='R' if sr>so else 'O' if so>sr else 'TIE'
    positive=so<2 and sr==2 and not open_
    b.update(C_O=o[0],E_O=o[1],C_R=r[0],E_R=r[1],S_O=so,S_R=sr,
             adequate=int(so==2),positive=int(positive),unresolved=int(open_),
             score_preference=target,annotator_preference=g['preference'])
    if act:
        b.update(repair=int(act=='REPLACE') if positive else None,
                 abstain=int(act=='ABSTAIN'),open_abstain=int(act=='ABSTAIN') if open_ else None,
                 protected_change=row['changed'] if so==2 else None,
                 unsupported_replace=int(act=='REPLACE' and row['warrant']=='UNSUPPORTED'))
    for field,prefix in [('scored_role',''),('cf_role','cf_')]:
        role=row.get(field)
        if role:
            val=g[role]
            b.update({prefix+'delta':min(val)-so,prefix+'delta_C':val[0]-o[0],
                      prefix+'delta_E':val[1]-o[1],prefix+'regressed_axis':int(any(v<u for v,u in zip(val,o)))})
    if p and row['status']!='skipped':
        b['preference_exact']=int(p==target)
        b['semantic_abstain']=int(p=='ABSTAIN')
        if g['preference']:
            b['external_vote_exact']=int(p==g['preference'])
        if p in ('O','R'):
            val=g[p]
            b.update(chosen_C2=int(val[0]==2),chosen_E2=int(val[1]==2),
                     chosen_full=int(min(val)==2),chosen_better=int(p==target) if target!='TIE' else None,
                     latent_improvement=int(p=='R' and sr>so),latent_loss=int(p=='R' and sr<so))
            if 'parsed_vote' in row:
                b['chosen_literal']=row[p+'_citation']
    if row.get('cf_role'):
        replace=row['cf_role']=='R'
        b['cf_change_adequate']=int(replace and not row['equal_text']) if so==2 else None
        b['cf_recall']=int(replace) if positive else None
    if row.get('valid_ballot'):
        for role in 'OR':
            for i,axis in enumerate('CE'):
                b[role+'_'+axis+'_match']=int(row[role+'_'+axis]==g[role][i])
    return b


@lru_cache(None)
def bootstrap(nneg2,nneg1,nzero,npos1,npos2):
    vals=[v for v,n in zip(range(-2,3),(nneg2,nneg1,nzero,npos1,npos2)) for _ in range(n)]
    if not vals:
        return None,None
    rng=random.Random(12051)
    samples=sorted(sum(rng.choices(vals,k=len(vals)))/len(vals) for _ in range(10000))
    return samples[249],samples[9749]


def wilson(s,n):
    if not n:
        return None,None
    p=s/n
    z=1.959964
    m=(p+z*z/(2*n))/(1+z*z/n)
    w=z*math.sqrt(p*(1-p)/n+z*z/(4*n*n))/(1+z*z/n)
    return max(0,m-w),min(1,m+w)


def values(rs,key):
    return [v[key] for v in rs if v.get(key) is not None]


def rate(d,rs,key):
    v=values(rs,key)
    s,n=sum(v),len(v)
    d[key+'_yes'],d[key+'_n'],d[key+'_rate']=s,n,ratio(s,n)
    d[key+'_lo'],d[key+'_hi']=wilson(s,n)


def effect(d,rs,key,prefix):
    vals=values(rs,key)
    count=Counter(vals)
    check(all(i in range(-2,3) for i in vals),'paired range')
    d[prefix+'n']=len(vals)
    d[prefix+'NEG']=ratio(sum(vals),len(vals))
    d[prefix+'lo'],d[prefix+'hi']=bootstrap(*(count[i] for i in range(-2,3)))
    d[prefix+'wins']=sum(v>0 for v in vals)
    d[prefix+'losses']=sum(v<0 for v in vals)
    d[prefix+'ties']=count[0]


def summarize(rs):
    d=dict(families=len(rs),actions=len(values(rs,'action')),missing=len(rs)-len(values(rs,'action')),
           advice=sum(v['action']=='ADVISE' for v in rs),replacements=sum(v['action']=='REPLACE' for v in rs),
           positive=sum(values(rs,'positive')),adequate=sum(values(rs,'adequate')),unresolved=sum(values(rs,'unresolved')))
    for pre in ('','cf_'):
        effect(d,rs,pre+'delta',pre)
        for k in ('delta_C','delta_E'):
            vals=values(rs,pre+k)
            d[pre+k]=ratio(sum(vals),len(vals))
    # Logical identification bounds only. No assigned score for missing outcomes.
    missing=[v for v in rs if v.get('delta') is None]
    lower=sum(values(rs,'delta'))-sum(v['S_O'] for v in missing)
    d['all_lower']=lower/len(rs)
    d['all_upper']=(lower+2*len(missing))/len(rs)
    d['all_NEG']=d['NEG'] if not missing else None
    d['NEG_changed']=ratio(sum(values(rs,'delta')),sum(v.get('changed')==1 and
                            v.get('delta') is not None for v in rs))
    for k in ('repair','protected_change','abstain','open_abstain','regressed_axis','unsupported_replace',
              'cf_change_adequate','cf_recall','semantic_abstain','preference_exact','external_vote_exact','chosen_better','chosen_C2',
              'chosen_E2','chosen_full','chosen_literal','latent_improvement','latent_loss','valid_ballot'):
        rate(d,rs,k)
    for k in ('CEvalid','citation','binding','C_match','E_match'):
        v=values(rs,'O_'+k)+values(rs,'R_'+k)
        d[k+'_yes'],d[k+'_n']=sum(v),len(v)
    for k in ('C','E'):
        selected=[x for x in rs if x.get('preference')=='R' and x['status']!='skipped']
        d['R_'+k+'2']=sum(v[k+'_R']==2 for v in selected)
    d['R_votes']=len(selected)
    d['R_full']=sum(v['S_R']==2 for v in selected)
    d['R_proven']=sum(v['warrant']=='PROVEN' for v in selected)
    d['invalid']=sum(v['status']=='invalid_response' for v in rs)
    return d


def costs(rs):
    d=dict(slots=len(rs),calls=sum(values(rs,'call')))
    for k in ('tokens_in','tokens_out','load_ms','chat_ms','slot_s'):
        d[k]=sum(values(rs,k)) if values(rs,k) else None
    if not d['calls']:
        d['tokens_in']=d['tokens_out']=0
    for k in ('chat_ms','slot_s','ttft_ms'):
        vals=sorted(values(rs,k))
        if vals:
            d[k+'_median']=st.median(vals)
            d[k+'_p95']=vals[math.ceil(.95*len(vals))-1]
    d['peak_resident_snapshot']=max(values(rs,'resident_bytes'),default=None)
    return d


def orders(rows):
    for arm in NEURAL:
        pairs=[(v,rows[f,arm,2]) for (f,a,d),v in rows.items() if a==arm and d==1]
        valid=[(x['preference'],y['preference']) for x,y in pairs if x['preference'] and y['preference']]
        stable=sum(x==y for x,y in valid)
        direct=sum({x,y}=={'R','O'} for x,y in valid)
        lo,hi=wilson(stable,len(valid))
        yield dict(arm=arm,pairs=len(pairs),both_valid=len(valid),stable=stable,direct_flips=direct,
                   stable_lo=lo,stable_hi=hi,action_stable=sum(x['action']==y['action'] for x,y in pairs
                   if x['action'] and y['action']),changed_ids=' '.join(x['family'] for x,y in pairs
                   if x['preference'] and y['preference'] and x['preference']!=y['preference']))


def main():
    cases,obs,actions,dirs,tickets=capture()
    refs=references(cases)
    rows=capture_rows(cases,obs,actions,dirs,tickets,refs)
    OUT.mkdir(exist_ok=True)
    data=[attach(row,label,lookup[row['family']]) for label,lookup in refs.items() for row in rows.values()]
    save('families.csv',data)
    save('order.csv',list(orders(rows)))
    groups=defaultdict(list)
    for row in data:
        for group in ('ALL',row['warrant'],row['topic'],row['stratum']):
            groups[row['reference'],row['arm'],row['deck'],group].append(row)
    summaries=[dict(reference=l,arm=a,deck=d,group=g,**summarize(rs))
               for (l,a,d,g),rs in sorted(groups.items())]
    save('endpoints.csv',summaries)
    expenses=[]
    for arm in ARMS:
        for deck in ([1,2] if arm in NEURAL else [1]):
            rs=[v for (f,a,d),v in rows.items() if a==arm and d==deck]
            expenses.append(dict(arm=arm,deck=deck,**costs(rs)))
    save('costs.csv',expenses)
    contrasts=[]
    for label in refs:
        for arm in ARMS:
            for comp in ['AR1','AR0-RAW','PROMPT_ONLY-RAW']:
                if arm==comp:
                    continue
                def byid(a):
                    return {x['family']:x for x in groups[label,a,1,'ALL']}
                left,right=byid(arm),byid(comp)
                matched=[(x,right[f]) for f,x in left.items() if x.get('delta') is not None
                         and right[f].get('delta') is not None]
                info=dict(reference=label,arm=arm,minus=comp,
                          changed_actions=sum(x['action']!=y['action'] for x,y in matched))
                effect(info,[{'v':x['delta']-y['delta']} for x,y in matched],'v','')
                info['distinct_visible']=sum(x['visible_hash']!=y['visible_hash'] for x,y in matched)
                info['discordance_lo'],info['discordance_hi']=wilson(info['distinct_visible'],len(matched))
                contrasts.append(info)
    save('contrasts.csv',contrasts)
    print('PASS',len(data),'rows',len(summaries),'summary rows')
    for s in summaries:
        if s['group']=='ALL' and s['deck']==1:
            print(*(s[k] for k in 'reference arm n NEG wins losses protected_change_yes protected_change_n repair_yes repair_n abstain_yes open_abstain_yes open_abstain_n cf_n cf_NEG cf_wins cf_losses'.split()))


if __name__=='__main__':
    main()
