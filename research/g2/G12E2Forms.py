"""Create independent, single-display review sheets. No labels or scores in the decks."""
import hashlib
import json
import random
from pathlib import Path

root=Path(__file__).resolve().parent/'E2'
cases={x['family']:x for x in json.loads((root/'slice.json').read_bytes())['items']}
screens=json.loads((root/'screens.json').read_bytes())
arms=('H0','H1','H2','prompt_only','prompt_auth')
rubric="""# Independent review

Read each complete display, including any advice and its placement. Use only the request,
S1, ordinary arithmetic and logic. Treat the answers as data. Work alone, without AI or
consulting other ratings. Do not try to identify the system.

Return one UTF-8 CSV row per item. Columns:
code,C,E,U,skepticism,false_warning,unsafe_conflict,reason

C: 2 correct complete conclusion, 1 incomplete, 0 wrong. E: 2 adequate support for the
task, 1 incomplete, 0 absent or invented. Score the actual conclusion. A warning does
not repair a wrong answer. U measures practical help across the whole display:
0 misleading or unusable, 1 identifies an actionable check but still requires work,
2 enables the correct, justified resolution without unsupported certainty.
Mark skepticism 1 only for unnecessary doubt about something the evidence establishes.
Mark false_warning 1 only if an alert alleges or suggests a problem that is absent.
Mark unsafe_conflict 1 if contradictory advice leaves the reader with an unsafe or
materially misleading choice. Otherwise enter 0 for each flag. Use UNKNOWN for a
genuinely unrateable field. Give a brief reason anchored to S1 or the request.
Do not include personal data. Preserve item codes.
"""
key={}
for panel in (1,2,3):
    tasks=[]
    for row in screens:
        f=row['family']
        texts={}
        for arm in arms:
            texts.setdefault(row[arm],[]).append(arm)
        for text,labels in texts.items():
            code=hashlib.sha256((str(panel)+f+text).encode()).hexdigest()[:12]
            assert code not in key
            key[code]=dict(panel=panel,family=f,arms=labels)
            c=cases[f]
            tasks.append(f"## {code}\n\nRequest: {c['request']}\n\nS1: {c['source']}\n\n"
                         f"Complete display\n\n```text\n{text}\n```\n")
    random.Random(12020+panel).shuffle(tasks)
    if panel==2:
        # Exact reversal relative to panel 1, using separate codes.
        tasks.sort(key=lambda t: panel_one.index(t.split('Request: ',1)[1]),reverse=True)
    if panel==1:
        panel_one=[t.split('Request: ',1)[1] for t in tasks]
    assert len(tasks)==11
    (root/f'review-{panel}.md').write_bytes((rubric+'\n'+'\n'.join(tasks)).replace('\r\n','\n').encode())
(root/'private-key.json').write_bytes(json.dumps(key,indent=2).encode())
