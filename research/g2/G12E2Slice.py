"""Refresh the portable slice from the verified D archive. No annotations."""
import json
from pathlib import Path
from G12E1 import capture, sha, check, SHA

out = Path(__file__).resolve().parent / 'E2'
cases, obs, actions, directional, tickets = capture()
selected = []
for fid in ('F108','F123','F120','F135'):
    case=cases[fid]
    group={(a['arm'],a['deck']):a for a in actions if a['family']==fid}
    original=case['original']
    for arm in ('AR1','AR5'):
        a=group[arm,'']
        check(a['action']=='ABSTAIN' and a['visible_sha256']==sha(original) and
              a['warrant']=='UNSUPPORTED' and a['authorized']=='False',arm)
    check(group['AR5','']['slot']==group['AR2','1']['slot'],'AR5 consultation')
    pair=[]
    for deck in ('1','2'):
        a=group['AR2',deck]
        x=obs[int(a['slot'])-1]
        ticket=tickets[x['task']]
        check(x['status']=='valid' and x['ticket_sha256']==sha(ticket['body']),'ticket')
        task=json.loads(ticket['body'])
        check(task['request']==case['user'] and task['sources']==case['history'] and
              sorted([task['A'],task['B']])==sorted([original,case['proposal']]),'pair')
        r='A' if task['A']==case['proposal'] else 'B'
        vote=x['ballot']['vote']
        check(a['preference']==('REVISED' if vote==r else 'ORIGINAL' if vote in 'AB' else vote),'vote')
        pair.append(dict(deck=x['deck'],slot=x['slot'],task=x['task'],revision=r,
                         ticket_sha256=x['ticket_sha256'],response_sha256=x['response_sha256'],
                         vote=a['preference'],O=x['ballot']['B' if r=='A' else 'A'],R=x['ballot'][r],
                         quote=x['quotes'][r],digest=x['metrics']['after']['AR2']['digest'],options=x['options']))
    check(pair[0]['revision']!=pair[1]['revision'],'reversed')
    prompt=directional[fid,'PROMPT_ONLY']
    y=obs[prompt['slot']-1]
    check(y['case_id']==fid and prompt['auth']['visible']==original and
          sha(prompt['raw']['visible'])==prompt['raw']['sha256'],'prompt')
    selected.append(dict(family=fid,source=case['history'][0],request=case['user'],original=original,
                         original_sha256=sha(original),source_sha256=sha(case['history'][0]),
                         gate=case['gate'],warrant=group['AR1','']['warrant'],votes=pair,
                         prompt_raw=prompt['raw']['visible'],prompt_slot=prompt['slot'],
                         prompt_options=y['options'],prompt_response=y['response_sha256']))
(out/'slice.json').write_bytes(json.dumps(dict(archive=SHA,items=selected),indent=2).encode())
