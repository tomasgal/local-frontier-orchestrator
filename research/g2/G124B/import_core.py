"""Core-only integrity and join. Never executes code from the return ZIP."""
import csv
import io
import sys
import zipfile
from pathlib import Path
import run

ROOT=Path(__file__).resolve().parents[4]
check=run.check


def unpack(original,returned,expected_sha,out,revision='B'):
    check(run.sha(returned.read_bytes())==expected_sha.lower(),'return SHA')
    check(revision in ('B','B.1'),'revision')
    src=original/f'G12.4-{revision}.zip'
    check(run.sha(src.read_bytes())==src.with_suffix('.zip.sha256').read_text().split()[0],'source SHA')
    with zipfile.ZipFile(src) as a, zipfile.ZipFile(returned) as z:
        check(len(z.namelist())==len(set(z.namelist())),'duplicate file')
        sums=z.read('SHA256SUMS').decode().splitlines()
        inventory=dict(line.split('  ',1)[::-1] for line in sums)
        check(set(inventory)==set(z.namelist())-{'SHA256SUMS'} and len(sums)==len(inventory),'inventory')
        for path,h in inventory.items():
            check(run.sha(z.read(path))==h,'member hash')
        for name in ('manifest.json','profile.json','routing.json','protocol.json'):
            check(a.read(name)==z.read(name),'changed plan '+name)
        schedule=a.read('requests.jsonl')
        expected_schedule=run.SCHEDULE if revision=='B' else '6081cf8bacb849f7692137908ff57d6b02e45643712896a52137abe5a1727ba1'
        check(run.sha(schedule)==expected_schedule,'schedule')
        jobs=schedule.splitlines()
        route=run.parse(z.read('routing.json'))
        obs=list(map(run.parse,z.read('capture/observations.jsonl').splitlines()))
        links=list(csv.DictReader(io.StringIO(z.read('capture/links.csv').decode())))
        pre=run.parse(z.read('preflight/passed.json'))
        check(pre['manifest']==run.sha(z.read('manifest.json')),'preflight')
        if revision=='B.1':
            from importlib.util import spec_from_file_location,module_from_spec
            spec=spec_from_file_location('budget_b1',Path(__file__).resolve().parent.parent/'G124B1/pressure.py')
            gate=module_from_spec(spec)
            spec.loader.exec_module(gate)
            proof=run.parse(z.read('preflight/capacity-b1.json'))
            check(proof['manifest']==pre['manifest'] and proof['preflight']==run.sha(z.read('preflight/passed.json')),'B.1 identity')
            def alternative(key,content):
                i=pre['checks'][key]['slot']
                text=z.read(f'preflight/{i:03}.txt').decode()
                old=run.parse(jobs[i-1])['messages'][1]['content']
                check(text.count(old)==1,'template')
                return proof['alternative_counts'][run.sha(text.replace(old,content,1).encode())]['tokens']
            counts={k:v['tokens'] for k,v in pre['checks'].items()}
            check(gate.budget(jobs,route,counts,alternative)==proof['checks'],'B.1 pressure')
        with (original/'private-map.csv').open(encoding='utf8',newline='') as f:
            join=list(csv.DictReader(f))
        check(len(links)==len(join)==len({x['cell_id'] for x in links})==96 and
              len(obs)<=len(jobs)==len(route)==50,'coverage')
        by_code={x['cell_id']:x for x in links}
        for slot,row in enumerate(obs,1):
            link=route[slot-1]
            path=f'capture/{slot:03}/'
            check(row['slot']==slot and row['cells']==link['cells'] and
                  row['job_sha256']==run.sha(jobs[slot-1])==link['sha256'] and
                  row['authorized'] is False and row['arbiter']=='H0','identity')
            if row['status']=='technical_error':
                check(slot==len(obs),'technical stop')
                continue
            check(z.read(path+'request.json')==jobs[slot-1],'wire')
            raw=z.read(path+'response.ndjson')
            frames=[run.parse(line) for line in raw.splitlines() if line.strip()]
            reply=''.join(v['message']['content'] for v in frames)
            check(frames[-1]['done'] and run.sha(raw)==row['wire_response_sha256'] and
                  run.sha(reply.encode())==row['response_sha256'],'response integrity')
            info=pre['checks'][link['sha256']]
            prefix=f'preflight/{slot:03}'
            check(run.sha(z.read(prefix+'.txt'))==info['render_sha256'] and
                  run.sha(z.read(prefix+'.json'))==info['token_sha256'],'token capture')
            check(row['tokens_in']==len(run.parse(z.read(prefix+'.json')))==info['tokens']==frames[-1]['prompt_eval_count']
                  and row['tokens_out']==frames[-1]['eval_count'] and
                  row['after']['context_length']==link['window'] and
                  row['tokens_in']+256<=link['window'],'context')
        expanded=[]
        for d in join:
            code=d['cell_id']
            link=by_code[code]
            i=int(d['slot'])
            check(link['slot']==str(i) and link['job_sha256']==d['job_sha256'] and
                  code in route[i-1]['cells'],'join')
            expected=obs[i-1] if i<=len(obs) else {}
            check(link['status']==expected.get('status','not_attempted') and
                  link['response_sha256']==expected.get('response_sha256',''),'return link')
            expanded.append(dict(d,status=link['status'],response_sha256=link['response_sha256']))
        out.mkdir(exist_ok=False)
        with (out/'joined.csv').open('x',encoding='utf8',newline='') as f:
            w=csv.DictWriter(f,expanded[0],lineterminator='\n')
            w.writeheader()
            w.writerows(expanded)
        print('Mapped',len(expanded),'cells, captured',len(obs),'slots. No scoring or authorization.')


if __name__=='__main__':
    rev=sys.argv[4] if len(sys.argv)>4 else 'B'
    unpack(ROOT/f'G12.4-{rev}-Core',Path(sys.argv[1]),sys.argv[2],Path(sys.argv[3]),rev)
