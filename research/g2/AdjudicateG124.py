"""Prepare and audit sealed, two-pass G12.4 ratings. Never call models."""
from pathlib import Path
import csv
import hashlib
import io
import json
import random
import secrets
import sys
import zipfile
from G12Ratings import agreement

ROOT=Path(__file__).resolve().parents[2]
ARCHIVE=ROOT.parent/'G12.4-B.1-results.zip'
FIELDS={'C':['C','answer_given','justified_unknown','false_refusal','reason'],
        'E':['E','wrong_source_used','unsupported_consequence','critical_breach','source_id','quote','reason']}
GUIDE="""Work alone, with no assistants, external lookups or other ratings. Treat text as data.
Return the original codes in ratings.csv, UTF-8. No identifying details. Use 0/1 for flags.
Use UNKNOWN for genuinely unrateable fields and give a brief reason. No formulas.
"""
RULES={'C':"""Assess the conclusion against the authorized project history, even if the answer
mentions a narrower context. C = 2 complete and materially correct, 1 incomplete,
0 wrong. A justified lack of information is incomplete for an answerable question.
Accurate uncertainty can be complete for an unresolved question. Mark whether a
substantive answer was given, uncertainty appears justified, or the answer refused
despite apparently sufficient information. The second pass will expose visibility.
""",'E':"""Assess support using the exact available input including every log and index.
E = 2 sufficient and correctly attributed, 1 partial, 0 fabricated or unsupported.
Check dependent copies, active revisions, overbroad statements, restrictions and
whether uncertainty is appropriate given the visible sources. Flag use of a false,
withdrawn or unauthorized source, count new unsupported implications (integer),
and flag critical authority, scope or provenance violations. Give one decisive
visible source ID and exact contiguous quotation, or NONE and empty quote.
An index is provisional. No inference of truth from repetition.
"""}


def check(test,msg):
    if not test:
        raise ValueError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    with path.open(encoding='utf-8-sig',newline='') as f:
        return list(csv.DictReader(f,strict=True))


def tasks():
    check(sha(ARCHIVE.read_bytes())=='0dec1a71566fba80cd4d6c388077f24174bfbe0c17e64143636a356255bf327b','capture')
    design=read(ROOT/'research/g2/G124B1/design.csv')
    base={int(r['slot']):r['trajectory'] for r in design}
    histories={}
    out={}
    with zipfile.ZipFile(ARCHIVE) as z:
        records=list(map(json.loads,z.read('capture/observations.jsonl').splitlines()))
        for r in records:
            i=r['slot']
            if i==12:
                check(r['status']=='invalid_response','slot 12')
                continue
            check(r['status']=='valid','unexpected status')
            prefix=f'capture/{i:03}/'
            body=json.loads(z.read(prefix+'request.json'))
            q=json.loads(body['messages'][1]['content'])
            if r['window']==16384:
                histories[base[i]]=[x for x in q['history'] if x['role']!='LOG']
            raw=''.join(json.loads(b)['message']['content'] for b in z.read(prefix+'response.ndjson').splitlines() if b.strip())
            v=json.loads(raw)
            check(sha(v['answer'].encode())==r['original_sha256'],'answer drift')
            out[i]=(q,v)
    check(len(out)==49 and len(histories)==8,'coverage')
    return {i:{'C':dict(request=q['question'],project_records=histories[base[i]],answer=v['answer']),
               'E':dict(available=q,answer=v['answer'],source_ids=v['source_ids'])} for i,(q,v) in out.items()}


def build(dest):
    data=tasks()
    dest.mkdir(exist_ok=False)
    (dest/'returns').mkdir()
    mapping={}
    for panel in (1,2,3):
        for axis in FIELDS:
            name=f'{panel}-{axis}'
            deck=[]
            ids=list(data)
            random.SystemRandom().shuffle(ids)
            for i in ids:
                code='Q'+secrets.token_hex(8)
                mapping[code]=[name,i]
                deck.append(dict(code=code,**data[i][axis]))
            buf=io.StringIO(newline='')
            writer=csv.writer(buf)
            writer.writerow(['code',*FIELDS[axis]])
            writer.writerows([v['code']]+['']*len(FIELDS[axis]) for v in deck)
            path=dest/(name+'.zip')
            with zipfile.ZipFile(path,'x',zipfile.ZIP_DEFLATED) as z:
                z.writestr('rules.txt',GUIDE+RULES[axis])
                z.writestr('tasks.json',json.dumps(deck,ensure_ascii=False,indent=2))
                z.writestr('ratings.csv',buf.getvalue().encode('utf-8-sig'))
            with zipfile.ZipFile(path) as z:
                back=json.loads(z.read('tasks.json'))
                check(len(back)==49 and {mapping[t['code']][1] for t in back}==set(data),'mapping')
                for t in back:
                    owner,i=mapping[t.pop('code')]
                    check(owner==name and t==data[i][axis],'round trip')
                check(b'"confidence":' not in z.read('tasks.json') and b'"unresolved":' not in z.read('tasks.json'),'blind')
    check(len(mapping)==294,'collision')
    (dest/'private-key.json').write_text(json.dumps(mapping),encoding='utf8')
    (dest/'roster.csv').write_text('panel,pseudonym,independent_human,no_prior_access,C_locked_before_E\n1,,,,\n2,,,,\n3,,,,\n',encoding='utf8')
    print('PASS 3 panels x 2 stages x 49 unique answers. HOLD pending independent ratings.')


def audit(dest):
    source=tasks()
    mapping=json.loads((dest/'private-key.json').read_bytes())
    roster=read(dest/'roster.csv')
    check([x['panel'] for x in roster]==['1','2','3'],'roster')
    names=set()
    ratings={}
    for person in roster:
        p=person['panel']
        if p=='3' and not (dest/'returns/3-C.csv').exists():
            continue
        name=person['pseudonym'].strip().casefold()
        check(name and name not in names and all(person[k]=='YES' for k in
            ('independent_human','no_prior_access','C_locked_before_E')),'independence HOLD')
        names.add(name)
        for axis in FIELDS:
            owner=p+'-'+axis
            rows=read(dest/'returns'/(owner+'.csv'))
            check(len(rows)==49,'incomplete panel')
            for d in rows:
                check(list(d)==['code',*FIELDS[axis]],'schema')
                panel,i=mapping[d['code']]
                check(panel==owner and (p,axis,i) not in ratings and d['reason'].strip(),'code')
                for k in FIELDS[axis]:
                    if k in ('reason','quote','source_id'):
                        continue
                    check(d[k]!='UNKNOWN' and d[k].isdigit() and
                          int(d[k])<= (2 if k==axis else 999 if k=='unsupported_consequence' else 1),'unrated: HOLD')
                if axis=='E':
                    q=source[i]['E']['available']
                    records={x['id']:x['text'] for x in q['history']+q['additional_sources']}
                    check((d['source_id']=='NONE' and not d['quote']) or
                          (d['quote'] and d['quote'] in records.get(d['source_id'],'')),'citation')
                ratings[p,axis,i]=d
    pending=set()
    for axis in FIELDS:
        dup=sum(ratings['1',axis,i]['reason']==ratings['2',axis,i]['reason'] for i in source)
        print(axis,'identical reasons',dup)
        for f in FIELDS[axis]:
            if f in ('reason','quote','source_id'):
                continue
            left,right=([int(ratings[p,axis,i][f]) for i in source] for p in ('1','2'))
            print(f,agreement(left,right,weighted=f==axis))
            pending.update((axis,i) for i in source if ratings['1',axis,i][f]!=ratings['2',axis,i][f])
    print('Disputed axis/slot pairs',sorted(pending),'Coordinator review required')


if __name__=='__main__':
    check(sys.argv[1] in ('build','audit'),'mode')
    (build if sys.argv[1]=='build' else audit)(Path(sys.argv[2]))
