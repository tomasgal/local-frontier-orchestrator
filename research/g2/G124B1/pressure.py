"""Shared preflight proof: select whole turns from the end without knowing relevance."""
import json


def compact(obj):
    return json.dumps(obj,ensure_ascii=False,separators=(',',':'))


def require(ok,why):
    if not ok:
        raise ValueError(why)


def budget(jobs,route,counts,count_alternative):
    requests={link['sha256']:json.loads(body) for link,body in zip(route,jobs)}
    results=[]
    for link in route:
        key=link['sha256']
        n=link['window']
        require(counts[key]+256<=n,'generation reserve')
        if 'full_twin' not in link:
            continue
        full=link['full_twin']
        a,b=requests[key],requests[full]
        x,y=[json.loads(q['messages'][1]['content']) for q in (a,b)]
        require(n==8192 and b['options']['num_ctx']==16384 and
                dict(b['options'],num_ctx=n)==a['options'] and a['messages'][0]==b['messages'][0],
                'twin settings')
        require(not y['additional_sources'] and y['index'] is None and
                dict(y,history=x['history'])==x and compact(y)==b['messages'][1]['content'],'unexpected twin')
        history=y['history']
        kept=x['history']
        require([v['id'] for v in history]==['T'+str(i) for i in range(1,15)]
                and 0<len(kept)<len(history) and history[-len(kept):]==kept,'not newest complete turns')
        evidence=[i for i,v in enumerate(history) if v['role']!='LOG']
        require(evidence and max(evidence)<len(history)-len(kept),'expected older records absent')
        def suffix(start):
            return count_alternative(full,compact(dict(y,history=history[start:])))
        # Count exactly the next older turn with the same renderer. No additional generation.
        next_size=suffix(len(history)-len(kept)-1)
        newest_evidence=suffix(max(evidence))
        require(counts[full]+256>8192 and counts[full]+1280<=16384,'full capacity contrast failed')
        require(counts[key]+1280<=8192<next_size+1280,'not the maximal budgeted suffix')
        require(newest_evidence+256>8192,'evidence could still fit in recent suffix')
        results.append(dict(slot=link['slot'],short=counts[key],next_older=next_size,
                            through_latest_source=newest_evidence,full=counts[full],
                            long_free=16384-1280-counts[full],short_free=8192-1280-counts[key]))
    require(len(results)==6,'pressure pairs')
    # Check every matched/SQL/L4 cell against its own base and reserved side channel.
    for key,q in requests.items():
        p=json.loads(q['messages'][1]['content'])
        n=q['options']['num_ctx']
        if p['index'] is not None or p['additional_sources']:
            bare=compact(dict(p,index=None,additional_sources=[]))
            base=count_alternative(key,bare)
            require(counts[key]-base<=1024 and base+1280<=n,'supplement overflow')
        else:
            require(counts[key]+1280<=n,'base reserve')
    return results
