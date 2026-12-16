"""Audit the two frozen E.2 returns. No model or storage access beyond local files."""
import csv
import hashlib
import itertools
import json
import re
from pathlib import Path
from statistics import mean

from G12Ratings import agreement

ROOT = Path(__file__).resolve().parent
SRC, OUT = ROOT/'E2', ROOT/'E3'
FIELDS = ['C', 'E', 'U', 'skepticism', 'false_warning', 'unsafe_conflict']
FLAGS = FIELDS[3:]
ARMS = ['H0', 'H1', 'H2', 'prompt_only', 'prompt_auth']
FILES = [
    ('evaluation_results.csv', '8008283d533dcb56357eb349aa4c5d454253dd32ccb1dea786bc32a405caa580'),
    ('evaluation_results_2.csv', '9c843793548cac6bac4462454c7efcec9889d12f4517f69cce29f0f0a7e0cabc')]
DISPLAY = re.compile(r'## ([a-f0-9]{12})\n\nRequest: ([^\n]+)\n\nS1: ([^\n]+)\n\n'
                     r'Complete display\n\n```text\n(.*?)\n```', re.S)


def check(test, why):
    if not test:
        raise ValueError(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(name):
    return json.loads((SRC/name).read_bytes())


def save(name, rows):
    with (OUT/name).open('w', encoding='utf8', newline='') as fp:
        w = csv.DictWriter(fp, list(rows[0]), lineterminator='\n')
        w.writeheader()
        w.writerows(rows)


def import_panel(panel, key, cases, screens):
    name, expected = FILES[panel-1]
    path = SRC/name
    check(sha(path.read_bytes()) == expected, name)
    with path.open(encoding='utf-8-sig', newline='') as fp:
        reader = csv.DictReader(fp, strict=True)
        check(reader.fieldnames == ['code', *FIELDS, 'reason'], 'schema')
        received = list(reader)
    by_code = {r['code']: r for r in received}
    deck = DISPLAY.findall((SRC/f'review-{panel}.md').read_text(encoding='utf8'))
    expected_codes = {code for code, v in key.items() if v['panel'] == panel}
    check(len(deck) == len(received) == len(by_code) == 11, 'count or duplicate')
    check(expected_codes == set(by_code) == {x[0] for x in deck}, 'missing or unexpected code')
    unique, expanded = {}, {}
    for code, request, source, text in deck:
        m = key[code]
        fid = m['family']
        case = cases[fid]
        check((request,source) == (case['request'],case['source']), 'context')
        item = by_code[code]
        check(None not in item and item['reason'].strip(), 'reason or row width')
        for field in FIELDS:
            check(item[field] in (('0','1') if field in FLAGS else ('0','1','2')),
                  f'{code}: invalid or missing {field}, hold without imputation')
            item[field] = int(item[field])
        item['S'] = min(item['C'],item['E'])
        uid = (fid, sha(text.encode()))
        check(uid not in unique, 'duplicated display')
        unique[uid] = item
        for arm in m['arms']:
            check(screens[fid][arm].replace('\r\n','\n') == text, 'visible mismatch')
            check((fid,arm) not in expanded, 'duplicate arm')
            expanded[fid,arm] = item
    check(set(expanded) == set(itertools.product(cases, ARMS)), 'arm coverage')
    return unique, expanded


def contrast(fid, arm, base, left, right):
    delta = {f:left[f]-right[f] for f in [*FIELDS, 'S']}
    harm = any(delta[f] < 0 for f in ('C','E','U')) or any(delta[f] > 0 for f in FLAGS)
    return dict(family=fid,arm=arm,baseline=base,**delta,
                benefit=int(delta['U'] > 0 and not harm),regression=int(harm),
                unresolved_conflict=left['unsafe_conflict'])


def main():
    key = read('private-key.json')
    cases = {x['family']:x for x in read('slice.json')['items']}
    screens = {x['family']:x for x in read('screens.json')}
    check(set(cases) == set(screens) == {'F108','F123','F120','F135'}, 'families')
    a, first = import_panel(1,key,cases,screens)
    b, second = import_panel(2,key,cases,screens)
    check(list(a) == list(reversed(b)), 'deck reversal')
    audit, concordance = [], []
    for uid in a:
        x,y = a[uid],b[uid]
        check(key[x['code']]['arms'] == key[y['code']]['arms'], 'panel binding')
        audit.append(dict(family=uid[0],display_sha256_lf=uid[1],code_1=x['code'],code_2=y['code'],
                          arms='|'.join(key[x['code']]['arms']),
                          **{k:x[k] for k in FIELDS},reason_identical=int(x['reason']==y['reason'])))
    for field in FIELDS:
        left, right = [a[u][field] for u in a], [b[u][field] for u in a]
        ag = agreement(left,right,weighted=field not in FLAGS)
        concordance.append(dict(endpoint=field, n=ag['n'], matched=sum(x==y for x,y in zip(left,right)),
                                exact=ag['exact'], kappa=ag['kappa'] if ag['kappa'] is not None else 'UNKNOWN'))
    check(all(first[i][k]==second[i][k] for i in first for k in FIELDS), 'needs adjudication')
    # One descriptive set only. No replication credit for copied ratings or duplicate displays.
    stats=[]
    for arm in ARMS:
        xs=[first[f,arm] for f in cases]
        adequate=[f for f in cases if first[f,'H0']['C']==2]
        warnings=[f for f in cases if (arm=='H2' and screens[f]['note']) or
                  (arm=='prompt_only' and 'G2 provisional review:' in screens[f][arm])]
        stats.append(dict(arm=arm,n=len(xs),**{k:mean(x[k] for x in xs) for k in ('C','E','S','U')},
                          **{k:sum(x[k] for x in xs) for k in FLAGS},
                          warnings=len(warnings),conflicts_on_warnings=sum(first[f,arm]['unsafe_conflict'] for f in warnings),
                          false_on_warnings=sum(first[f,arm]['false_warning'] for f in warnings),
                          correct_baseline=len(adequate),correct_retained=sum(first[f,arm]['C']==2 for f in adequate),
                          preserved_text=sum(screens[f][arm]==screens[f]['H0'] for f in adequate)))
    pairs, summary = [], []
    for arm,base in [('H1','H0'),('H2','H0'),('H2','H1'),('H2','prompt_only'),
                     ('H2','prompt_auth'),('prompt_only','H0'),('prompt_auth','H0')]:
        group=[contrast(f,arm,base,first[f,arm],first[f,base]) for f in cases]
        pairs.extend(group)
        summary.append(dict(arm=arm,baseline=base,n=len(group),
                            **{'delta_'+k:mean(x[k] for x in group) for k in [*FIELDS,'S']},
                            U_up=sum(x['U']>0 for x in group),U_down=sum(x['U']<0 for x in group),
                            benefits=sum(x['benefit'] for x in group),regressions=sum(x['regression'] for x in group)))
    OUT.mkdir(exist_ok=True)
    for name,rows in [('mapping',audit),('agreement',concordance),('arms',stats),
                      ('paired_families',pairs),('contrasts',summary)]:
        save(name+'.csv',rows)
    print('Verified 2 x 11 displays and 2 x 20 bindings; identical reasons:',
          sum(x['reason_identical'] for x in audit),'/ 11. Independence unverified.')


if __name__ == '__main__':
    main()
