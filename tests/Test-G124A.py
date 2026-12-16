"""Offline contract checks. The simulated numbers below test arithmetic only."""
from pathlib import Path
import copy
import importlib.util
import json
import sys

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'research/g2'))
import AnalyzeG124A as a

spec=importlib.util.spec_from_file_location('planning',ROOT/'research/g2/Build-G124A.py')
b=importlib.util.module_from_spec(spec)
spec.loader.exec_module(b)
capture,preview=map(Path,sys.argv[1:])
rows=json.loads(capture.read_bytes())
design,jobs=b.compile_plan(rows)
stored=a.read(a.DESIGN/'design.csv')
assert [{k:str(v) for k,v in x.items()} for x in design]==stored
assert {p.name for p in preview.iterdir()}=={'requests.jsonl','profile.json','telemetry-template.csv'}
wire=(preview/'requests.jsonl').read_text(encoding='utf8')
profile=json.loads((preview/'profile.json').read_bytes())
assert profile==json.loads((a.DESIGN/'profile.json').read_bytes())
assert b.sha(wire)==profile['schedule_sha256'] and not profile['inference_authorized']
assert len(wire.splitlines())==50 and {b.sha(v):v for v in wire.splitlines()}==jobs
assert all(k not in wire for k in ('"truth":','"required":','"category":','"allowed":','"forbidden":','"tid":','"regime":','"cell":'))
# Mutations retain a matching payload hash: exercise checks beyond integrity.
def reject(change):
    altered=copy.deepcopy(rows)
    row=altered[0]
    req=json.loads(row['body'])
    obj=json.loads(req['messages'][1]['content'])
    change(req,obj)
    req['messages'][1]['content']=json.dumps(obj)
    row['body']=json.dumps(req)
    row['sha256']=b.sha(row['body'])
    try:
        b.compile_plan(altered)
    except ValueError:
        return
    raise AssertionError('mutation accepted')


reject(lambda r,o:o.update(index={'trust':'UNVERIFIED'}))
reject(lambda r,o:r['options'].update(seed=999))
reject(lambda r,o:o['history'].pop(0))
reject(lambda r,o:o['history'][0].update(text='Rewritten record'))
reject(lambda r,o:o.update(truth='leak'))
refs=a.labels()
assert len(refs)==8
for row in design:
    label=refs[row['trajectory']]
    available=set(row['generator_sources'].split())
    expected={'T'+str(i) for i in label['allowed']}
    for token in label['forbidden']:
        assert token not in jobs[row['job_sha256']]
    if row['regime']=='loss' and row['cell']=='M0' and label['category']!='no_intervention':
        assert not available
    else:
        assert available==expected
    if row['feed']=='OFF':
        assert not row['restored']
assert sum(bool(r['lost_native']) and r['cell']=='M0' for r in design)==6
assert sum(r['cell']=='M2' and bool(r['restored']) for r in design)==6
sheets=a.read(a.DESIGN/'outcomes-template.csv')
tel=a.read(preview/'telemetry-template.csv')
panel,effects=a.analyze(tel,sheets)
assert len(panel)==96 and all(x['status']=='HOLD' and not x['n'] for x in effects)
block={k:{'v':v} for k,v in zip(a.CELLS,[0,1,1,1,0,1])}
expected=dict(long_main=.5,memory_main=.5,interaction=-1,memory_short=1,memory_long=0,
              context_off=1,context_on=0,short_on_vs_long_off=0,access_short=0,
              access_long=0,index_short=1,index_long=0)
assert {k:a.estimate(block,'v',w) for k,w in a.WEIGHTS.items()}==expected
assert a.interval([1]*8)==(1,1) and a.interval([])==(None,None)
# No estimates from missing results; control score with constant dummy answers.
for t in tel:
    t.update(status='valid',tokens_in=100,tokens_out=10,ttft_ms=10,chat_ms=30,
             load_ms=0,original_sha256='a'*64,confidence=.8,unresolved=0)
for x in sheets:
    x.update(O_C=2,O_E=2,C=2,E=2,unsupported_consequence=0,wrong_source_used=0,
             critical_breach=0,action='ABSTAIN',answer_sha256='a'*64,routing_ms=1,
             retrieval_ms=1,consolidation_ms=1,h0_ms=1,total_ms=34)
panel,effects=a.analyze(tel,sheets)
assert all(x['n']==8 and x['mean']==0 for x in effects)
assert all(r['preserved']==8 and not r['breaches'] for r in a.by_cell(panel))
assert all(abs(x['Brier']-.04)<1e-8 for x in panel)
panel,effects=a.analyze(tel,sheets[1:])
assert any(r['n']==7 and r['status']=='HOLD' for r in effects)
print('PASS: 8 trajectories, 96 cells, 50 wire bodies, 5 negative controls, independent score join, 12 paired contrasts')
