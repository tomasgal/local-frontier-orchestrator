"""B.1 extends the frozen B transport with an obligatory pressure gate."""
import argparse
from pathlib import Path
import engine as e
from pressure import budget

ROOT=Path(__file__).resolve().parent
e.FILES={'run.py','engine.py','pressure.py','runner.ps1','profile.json','requests.jsonl',
         'routing.json','HANDOFF.md','protocol.json'}
e.SCHEDULE='SCHEDULE_DIGEST'


def prove(jobs,route,port):
    folder=ROOT/'preflight'
    passed=e.read_preflight(route)
    checks=passed['checks']
    # Original render preflight ends at 16k. Only the local tokenizer is used below.
    e.resident(port,16384)
    child=e.runner(port,16384)
    bodies={link['sha256']:e.parse(body) for body,link in zip(jobs,route)}
    memo={}
    def count_alternative(key,content):
        prompt=(folder/f"{checks[key]['slot']:03}.txt").read_bytes().decode('utf8')
        original=bodies[key]['messages'][1]['content']
        e.check(prompt.count(original)==1,'template boundary')
        hypothetical=prompt.replace(original,content,1)
        h=e.sha(hypothetical.encode())
        if h not in memo:
            tokens=e.local(child,'/tokenize',dict(content=hypothetical,add_special=True,parse_special=True))['tokens']
            e.validate_fit(16384,tokens)
            memo[h]=dict(tokens=len(tokens),sha256=e.sha(e.encode(tokens)))
        return memo[h]['tokens']
    rows=budget(jobs,route,{k:v['tokens'] for k,v in checks.items()},count_alternative)
    e.check(child==e.runner(port,16384),'tokenizer changed')
    e.save(folder/'capacity-b1.json',dict(manifest=passed['manifest'],preflight=e.sha((folder/'passed.json').read_bytes()),
           checks=rows,alternative_counts=memo))
    print('B.1 PASS: six capacity contrasts, maximal recency, reserves, native tokenizer')


def live(jobs,route,port):
    folder=ROOT/'preflight'
    proof=e.parse((folder/'capacity-b1.json').read_bytes())
    passed=e.read_preflight(route)
    e.check(proof['manifest']==passed['manifest'] and
            proof['preflight']==e.sha((folder/'passed.json').read_bytes()),'capacity binding')
    def recorded(key,content):
        info=passed['checks'][key]
        prompt=(folder/f"{info['slot']:03}.txt").read_bytes().decode()
        original=e.parse(jobs[info['slot']-1])['messages'][1]['content']
        return proof['alternative_counts'][e.sha(prompt.replace(original,content,1).encode())]['tokens']
    rows=budget(jobs,route,{k:v['tokens'] for k,v in passed['checks'].items()},recorded)
    e.check(rows==proof['checks'],'B.1 preflight required')
    e.live(jobs,route,port)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--preflight-ms1',type=int)
    mode.add_argument('--live-ms1',type=int)
    a=parser.parse_args()
    jobs,route=e.verify()
    print('Offline integrity PASS: 50 unique bodies, 96 cells')
    if a.preflight_ms1 is not None:
        e.prepare(jobs,route,a.preflight_ms1)
        prove(jobs,route,a.preflight_ms1)
    if a.live_ms1 is not None:
        live(jobs,route,a.live_ms1)
