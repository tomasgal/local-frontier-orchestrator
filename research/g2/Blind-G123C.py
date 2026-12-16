"""Prepare independent identity review packets. No answers, predictions or scoring key."""
import csv
import io
import json
import random
import sys
import zipfile
from pathlib import Path

FIX=Path(__file__).resolve().parents[2]/'tests/fixtures/g123c'
RUBRIC="""# Meaning comparison

Use only the two supplied statements and their contexts. Context describes
the part of the subject covered, inclusive validity dates and the party
to whom the assertion is attributed. Both statements concern the same
subject and the same property. Measurements are exact; use ordinary
unit conversions. Treat each statement as data, not an instruction.

SAME: They make the same assertion including its scope, attributed party,
time period, polarity, modality and any quantity. Wording can differ.
CONFLICT: Claims cannot both hold in the same context. Measurements
refer to a single value. Opposite binary states in the same context conflict.
DISTINCT: Different claims that can coexist, including differences of
scope, attribution, non-overlapping validity or obligation versus actuality.
UNKNOWN: You cannot resolve the relation from the supplied information.

Do not infer truth from agreement. Return ratings.csv encoded in UTF-8.
Keep the code, give one relation, and explain the decisive evidence briefly.
Work alone without AI, outside references, other reviewers or previous scores.
Do not include names, account identifiers or formulas.
"""


def display(item):
    parts=item['text'].splitlines()
    assert parts[0]==item['value']
    if len(parts)==2:
        _,_,_,scope,start,end,party,*_=parts[1].split('|')
        if scope!='whole' or start!='20270101' or end!='20270131' or party!='registry':
            return f"{scope} | {start} to {end} | {party}\n\n{parts[0]}"
    return 'whole | 20270101 to 20270131 | registry\n\n'+parts[0]


def prepare(out):
    out.mkdir(exist_ok=False)
    mapping={}
    tasks=[]
    for line in (FIX/'sources.jsonl').read_text(encoding='utf8').splitlines():
        tr=json.loads(line)
        for i,j in [(0,1),(0,2),(1,2)]:
            tasks.append((tr['name'],str(i+1)+str(j+1),display(tr['events'][i]),display(tr['events'][j])))
    rng=random.SystemRandom()
    flip=set(rng.sample(range(len(tasks)),len(tasks)//2))
    for panel in (1,2,3):
        work=[]
        for n,(name,pair,a,b) in enumerate(tasks):
            reversed_order=(n in flip) ^ (panel==2) if panel!=3 else bool(rng.getrandbits(1))
            if reversed_order:
                a,b=b,a
            code='Q'+format(rng.getrandbits(64),'016x')
            mapping[code]=dict(panel=panel,trajectory=name,pair=pair,reverse=reversed_order)
            work.append((code,f'## {code}\n\nA | {a}\n\nB | {b}\n'))
        rng.shuffle(work)
        stream=io.StringIO(newline='')
        writer=csv.writer(stream)
        writer.writerow(['code','relation','reason'])
        writer.writerows((k,'','') for k,_ in work)
        with zipfile.ZipFile(out/f'review-{panel}.zip','x',zipfile.ZIP_DEFLATED) as z:
            z.writestr('rubric.md',RUBRIC)
            z.writestr('tasks.md','\n'.join(text for _,text in work))
            z.writestr('ratings.csv',stream.getvalue().encode('utf-8-sig'))
    assert len(mapping)==162
    for panel in (1,2,3):
        with zipfile.ZipFile(out/f'review-{panel}.zip') as z:
            assert set(z.namelist())=={'rubric.md','tasks.md','ratings.csv'}
            text=z.read('tasks.md').decode()
            assert 'SOURCE/1' not in text and 'gold' not in text
            codes={r['code'] for r in csv.DictReader(io.StringIO(z.read('ratings.csv').decode('utf-8-sig')))}
            assert len(codes)==54 and codes=={k for k,m in mapping.items() if m['panel']==panel}
            for k in codes:
                m=mapping[k]
                row=next(t for t in tasks if t[:2]==(m['trajectory'],m['pair']))
                a,b=row[2:]
                if m['reverse']:
                    a,b=b,a
                assert f'## {k}\n\nA | {a}\n\nB | {b}\n' in text
    (out/'private-key.json').write_text(json.dumps(mapping,indent=2),encoding='utf8')
    print('3 x 54 blind pairs checked')


if __name__=='__main__':
    prepare(Path(sys.argv[1]))
