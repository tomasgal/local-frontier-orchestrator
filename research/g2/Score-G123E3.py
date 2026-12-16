"""Read-only scoring of frozen E.2 observations. Never import or invoke the validator."""
import csv
import hashlib
import json
import statistics
import zipfile
from collections import Counter
from pathlib import Path

HERE=Path(__file__).resolve().parent
DEV=HERE.parents[2]
FIX=HERE.parents[1]/'tests/fixtures/g123c'
OUT=HERE/'G123E3'
CORE=DEV/'G12.3-E.1-Core'
RESULTS=DEV/'G12.3-E-results.zip'
REFS=('gold','review_1','review_2')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_csv(path):
    with path.open(encoding='utf-8-sig',newline='') as stream:
        return list(csv.DictReader(stream))


def write(name,rows):
    with (OUT/name).open('w',encoding='utf8',newline='') as stream:
        writer=csv.DictWriter(stream,rows[0],lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)


def references():
    gold={(r['name'],pair):label for r in map(json.loads,(FIX/'gold.jsonl').read_bytes().splitlines())
          for pair,label in r['pairs'].items()}
    require(sha((FIX/'gold.jsonl').read_bytes().replace(b'\r\n',b'\n'))==
            'c313a9492df0bbfd0fc715361e7360af59753db4a5192417dc4b412a60c66634','gold')
    result={'gold':gold}
    links=read_csv(HERE/'G123D/mapping.csv')
    for n,h in enumerate(('831ac4ec25515cfc9fe083496ab3051e784aa1a7d0c4523d35a0a1337dd198df',
                          '3da4be5ccfa3f35182185299fe06dd5e7bf136560b6cae4aec6db9d538c0406e'),1):
        path=HERE/f'G123D/ratings_review_{n}.csv'
        require(sha(path.read_bytes())==h,'rating bytes')
        lookup={r['code']:r['relation'] for r in read_csv(path)}
        data={(m['trajectory'],m['pair']):lookup[m[f'code_{n}']] for m in links}
        require(data.keys()==gold.keys() and len(data)==54,'D coverage')
        result[f'review_{n}']=data
    return result


def audit():
    package=CORE/'G12.3-E.1.zip'
    require(sha(package.read_bytes())=='9c94c11c04d6fa738501f81599c4cea014425e231704856a39fdfc9a785b7193','E.1')
    require(sha(RESULTS.read_bytes())=='fedd3eb6f8186da88199abaf2eba1d4f5e8956b356c18a5eefa726f66ed1bd69','MS1')
    mapping=json.loads((CORE/'private-key.json').read_bytes())
    unresolved={(r['name'],r['pair']) for r in read_csv(HERE/'G123C/pairs.csv')
                if r['arm']=='M3' and r['observed']=='UNKNOWN'}
    source={r['name']:r['events'] for r in map(json.loads,(FIX/'sources.jsonl').read_bytes().splitlines())}
    rows=[]
    with zipfile.ZipFile(package) as p,zipfile.ZipFile(RESULTS) as z:
        require(p.read('manifest.json')==z.read('manifest.json') and len(z.namelist())==22,'manifest')
        tasks=json.loads(p.read('tickets.json'))
        obs=list(map(json.loads,z.read('observations.jsonl').splitlines()))
        require(len(tasks)==len(obs)==len(mapping)==10 and {t['task'] for t in tasks}==mapping.keys(),'slots')
        for i,(t,x) in enumerate(zip(tasks,obs),1):
            code=t['task']
            m=mapping[code]
            require(x['slot']==i and x['task']==code and x['ticket_sha256']==m['ticket_sha256'],'join')
            expected=[source[m['trajectory']][int(n)-1]['text'] for n in m['pair'].split(':')]
            for side,text in zip('AB',expected[::-1] if m['reverse'] else expected):
                require(t[side]['text']==text.splitlines()[0] and
                        x['sources'][side]['text_sha256']==sha(t[side]['text'].encode()),'source linkage')
            body=z.read(f'{i:03}/request.json')
            req=json.loads(body)
            require(req['model']==x['model']=='m06-q4-q4:latest' and req['options']==x['options']
                    and x['backend']=='0.40.22' and x['digest']==
                    '87ac37d132039bb23a804acf2cbed34e03f7f55d8cc4bfa55fa51f213339c27d','capture profile')
            ticket=req['messages'][1]['content'].encode()
            require(sha(body)==x['request_sha256'] and sha(ticket)==x['ticket_sha256'] and
                    json.loads(ticket)==t,'wire request')
            frames=[json.loads(line) for line in z.read(f'{i:03}/response.ndjson').splitlines() if line.strip()]
            raw=''.join(f['message']['content'] for f in frames)
            require(sha(raw.encode())==x['response_sha256'] and frames[-1]['done'],'wire response')
            metrics=x['metrics']
            for field in ('prompt_eval_count','eval_count','total_duration','load_duration',
                          'eval_duration','prompt_eval_duration','done_reason'):
                require(metrics[field]==frames[-1][field],'telemetry')
            # Inspect only the three literal diagnostic labels. No repairs, quote
            # checks, schema retries, fallback, candidate creation or authorization.
            raw_fields=json.loads(raw)
            c=x['candidate']
            op=x['status'] in ('valid','abstained')
            require(op==(c is not None) and x['authorized'] is False and x['consolidation']=='INHIBIT'
                    and x['semantic_trust']=='UNVERIFIED','recorded decision')
            rows.append(dict(slot=i,code=code,trajectory=m['trajectory'],pair=m['pair'].replace(':',''),
                order='reverse' if m['diagnostic'] else 'primary',reverse=m['reverse'],status=x['status'],
                error=x.get('error',''),operational=c['relation'] if op else '',
                evidence=c['evidence_claim'] if op else '',uncertainty=c['uncertainty'] if op else '',
                diagnostic=raw_fields.get('relation',''),diagnostic_evidence=raw_fields.get('evidence',''),
                diagnostic_uncertainty=raw_fields.get('uncertainty',''),host=x['host_evidence'],
                authorization=x['consolidation'],tokens_in=metrics['prompt_eval_count'],
                tokens_out=metrics['eval_count'],load_s=metrics['load_duration']/1e9,
                ttft_ms=round(metrics['ttft_ms'],3),chat_ms=round(metrics['chat_ms'],3),
                elapsed_s=round(x['elapsed_s'],4),resident=metrics['after']['size'],
                vram=metrics['after']['size_vram'],ticket_sha256=x['ticket_sha256'],
                response_sha256=x['response_sha256']))
    require(len(unresolved)==5 and {(m['trajectory'],m['pair']) for m in mapping.values()}==unresolved,'subset')
    return rows


def main():
    rows=audit()
    refs=references()
    for r in rows:
        for name,answers in refs.items():
            r[name]=answers[r['trajectory'],r['pair']]
    pairs=[]
    for name,pair in sorted({(x['trajectory'],x['pair']) for x in rows}):
        matched=[x for x in rows if (x['trajectory'],x['pair'])==(name,pair)]
        a,b=sorted(matched,key=lambda x:x['order'])
        require(a['order']=='primary' and b['order']=='reverse' and a['reverse']!=b['reverse'],'orientation')
        pairs.append(dict(trajectory=name,pair=pair,primary=a['slot'],reverse=b['slot'],
                          primary_op=a['operational'],reverse_op=b['operational'],
                          stable_op=a['operational']==b['operational'] if a['operational'] and b['operational'] else '',
                          primary_diag=a['diagnostic'],reverse_diag=b['diagnostic'],
                          stable_diag=a['diagnostic']==b['diagnostic'],
                          evidence_diag_stable=a['diagnostic_evidence']==b['diagnostic_evidence'],
                          uncertainty_diag_stable=a['diagnostic_uncertainty']==b['diagnostic_uncertainty'],
                          authorization='INHIBIT'))
    scores=[]
    for name in REFS:
        for endpoint in ('operational','diagnostic'):
            for order in ('primary','reverse','both'):
                subset=[x for x in rows if order=='both' or x['order']==order]
                usable=[x for x in subset if x[endpoint]]
                scores.append(dict(reference=name,endpoint=endpoint,order=order,n=len(subset),available=len(usable),
                    hits=sum(x[endpoint]==x[name] for x in usable),
                    same_hits=sum(x[endpoint]==x[name]=='SAME' for x in usable),
                    conflict_hits=sum(x[endpoint]==x[name]=='CONFLICT' for x in usable),
                    authorized=0))
    OUT.mkdir(exist_ok=True)
    write('slots.csv',rows)
    write('pairs.csv',pairs)
    write('scores.csv',scores)
    summary={'sha256':sha(RESULTS.read_bytes()),'counts':{},'performance':{}}
    for k in ('status','error','evidence','uncertainty','diagnostic_evidence','diagnostic_uncertainty','host','authorization'):
        summary['counts'][k]=Counter(x[k] for x in rows if x[k])
    for k in ('stable_op','stable_diag','evidence_diag_stable','uncertainty_diag_stable'):
        observed=[x[k] for x in pairs if x[k]!='']
        summary['counts'][k]={'matched':sum(observed),'n':len(observed)}
    for label,batch in [('total',rows),('after_first',rows[1:]),('accepted',[x for x in rows if x['operational']]),
                        ('rejected',[x for x in rows if x['status']=='invalid_response'])]:
        values={'slots':len(batch)}
        for k in ('tokens_in','tokens_out','load_s','chat_ms','ttft_ms','elapsed_s'):
            series=[x[k] for x in batch]
            values[k+'_sum']=round(sum(series),6)
            values[k+'_median']=round(statistics.median(series),6)
            # Nearest rank p95 is the maximum in these groups of at most ten.
            values[k+'_p95']=max(series)
        summary['performance'][label]=values
    (OUT/'summary.json').write_text(json.dumps(summary,indent=2)+'\n',encoding='utf8')
    print(summary['counts'])


if __name__=='__main__':
    main()
