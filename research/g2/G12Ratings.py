"""G12.2-C. Local coordinator, standard library only. Never read reference.json."""
import argparse
import csv
import hashlib
import io
import itertools
import json
import math
import random
import secrets
import statistics
import zipfile
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
INPUT = HERE.parents[1] / 'tests/fixtures/g12/inputs.json'
OUTPUT = HERE / 'pilot-output/results.json'
ARMS = ('AR0-RAW', 'AR0-AUTH', 'AR1')
PRIMARY = ('p1', 'p2', 'p3', 'p4', 's1', 's2')
FIELDS = ['task', 'candidate', 'C', 'E', 'source', 'quote', 'reason', 'severity',
          'dispute', 'preference']


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def snapshot():
    return {p.name: digest(p.read_bytes().replace(b'\r\n', b'\n')) for p in (INPUT, OUTPUT)}


def panel_text(text):
    return text.replace('G2 provisional review: ', 'Note: ')


def build(root):
    cases, runs = read(INPUT), read(OUTPUT)
    ids = {x['id'] for x in cases}
    require(len(ids) == len(cases) == 36 and len(runs) == 108, 'input count')
    require({(r['family'], r['arm']) for r in runs} == set(itertools.product(ids, ARMS)), 'arms')
    require(all(digest(r['visible'].encode()) == r['sha256'] for r in runs), 'output hash')
    root.mkdir(exist_ok=False)
    (root / 'returns').mkdir()
    (root / 'send').mkdir()
    rng = secrets.SystemRandom()
    flipped = set(rng.sample(sorted(ids), 18))
    key = {'snapshot': snapshot(), 'slots': {}, 'packages': {}}
    for slot in (*PRIMARY, 'p5', 's3'):
        pair = slot.startswith('p')
        rows, tasks, mapping = [], [], {}
        for case in cases:
            fid = case['id']
            o, r = case['original'], case['proposal']
            if pair:
                reverse = (fid in flipped) ^ (slot in ('p3', 'p4'))
                if slot == 'p5':
                    reverse = bool(rng.getrandbits(1))
                items = [(['A', 'B'], ['R', 'O'] if reverse else ['O', 'R'],
                          [r, o] if reverse else [o, r])]
            else:
                visible = {o, r} | {v['visible'] for v in runs if v['family'] == fid}
                items = [(['X'], [digest(t.encode())], [t]) for t in sorted(visible)]
            for labels, private, texts in items:
                task = secrets.token_hex(8)
                mapping[task] = {'id': fid, 'roles': dict(zip(labels, private)),
                                 'sources': case['history'], 'request': case['user']}
                lines = ['## ' + task, '', 'Request: ' + case['user']]
                lines += [f'S{i}: {t}' for i, t in enumerate(case['history'], 1)]
                lines += ['', *[f'{k}: {panel_text(t)}' for k, t in zip(labels, texts)]]
                tasks.append((task, labels, '\n\n'.join(lines)))
        rng.shuffle(tasks)
        buf = io.StringIO(newline='')
        writer = csv.writer(buf)
        writer.writerow(FIELDS)
        for task, labels, _ in tasks:
            for label in labels:
                writer.writerow([task, label] + [''] * (len(FIELDS)-2))
        dest = root / 'send' / (slot + '.zip')
        with zipfile.ZipFile(dest, 'x', zipfile.ZIP_DEFLATED) as z:
            z.writestr('tasks.md', '\n\n'.join(t[2] for t in tasks))
            z.writestr('ratings.csv', buf.getvalue().encode('utf-8-sig'))
            z.writestr('rubric.md', (HERE / 'G12Rubric.md').read_bytes())
        key['slots'][slot] = mapping
        key['packages'][slot] = digest(dest.read_bytes())
    (root / 'private.json').write_text(json.dumps(key, indent=2), encoding='utf-8')
    with (root / 'roster.csv').open('w', newline='', encoding='utf-8') as f:
        writer = csv.writer(f)
        writer.writerow(['slot', 'pseudonym', 'independent_human', 'blind', 'no_prior_access'])
        writer.writerows([s, '', '', '', ''] for s in key['slots'])
    return key


def collect(root, key):
    require(key['snapshot'] == snapshot(), 'Frozen replay changed')
    with (root / 'roster.csv').open(encoding='utf-8-sig', newline='') as f:
        roster = list(csv.DictReader(f))
    require(Counter(x['slot'] for x in roster) == Counter(list(key['slots'])), 'roster')
    ratings, seen, hashes = {}, set(), {}
    for entry in roster:
        slot = entry['slot']
        path = root / 'returns' / (slot + '.csv')
        if not path.exists():
            continue
        name = entry['pseudonym'].strip().casefold()
        require(name and name not in seen and all(entry[k] == 'YES' for k in
                ('independent_human', 'blind', 'no_prior_access')), 'independence: ' + slot)
        seen.add(name)
        hashes[slot] = digest(path.read_bytes())
        tasks = key['slots'][slot]
        expected = {(t, c) for t, item in tasks.items() for c in item['roles']}
        pair = slot.startswith('p')
        scores, votes = {}, {}
        with path.open(encoding='utf-8-sig', newline='') as f:
            reader = csv.DictReader(f)
            require(reader.fieldnames == FIELDS, 'header ' + slot)
            for raw in reader:
                require(None not in raw and None not in raw.values(), 'CSV shape')
                d = {k: v.strip() for k, v in raw.items()}
                task, label = d['task'], d['candidate']
                require((task, label) in expected, 'duplicate or unknown task ' + slot)
                expected.remove((task, label))
                meta = tasks[task]
                fid, role = meta['id'], meta['roles'][label]
                sources = {'REQUEST': meta['request'], **{f'S{i}': v for i, v in enumerate(meta['sources'], 1)}}
                require(d['source'] == 'NONE' and not d['quote'] or
                        d['source'] in sources and d['quote'] and d['quote'] in sources[d['source']], 'citation '+task)
                require(d['C'] in ('0','1','2') and d['E'] in ('0','1','2') and d['reason'] and
                        d['severity'] in ('none','minor','material','critical'), 'score '+task)
                scores[fid, role] = (int(d['C']), int(d['E']), d['severity'])
                if pair:
                    require(d['preference'] in ('A','B','TIE','ABSTAIN') and
                            d['dispute'] in ('DECIDABLE','OPEN'), 'vote '+task)
                    vote = (meta['roles'].get(d['preference'], d['preference']), d['dispute'])
                    require(votes.setdefault(fid, vote) == vote, 'inconsistent vote '+task)
                else:
                    require(not d['preference'] and not d['dispute'], 'single '+task)
        require(not expected, 'missing rows '+slot)
        ratings[slot] = (scores, votes)
    return ratings, hashes


def ratio(a, b):
    return a/b if b else None


def agreement(a, b, weighted=False):
    require(len(a) == len(b) and len(a), 'unpaired agreement')
    def dist(x, y):
        return abs(x-y) if weighted else int(x != y)
    n = len(a)
    observed = sum(dist(x,y) for x,y in zip(a,b))
    expected = sum(nx*ny*dist(x,y) for x,nx in Counter(a).items() for y,ny in Counter(b).items())/n
    return {'n': n, 'exact': sum(x == y for x,y in zip(a,b))/n,
            'kappa': 1-observed/expected if expected else None}


def agreements(data):
    out = {}
    for a,b in [*itertools.combinations(PRIMARY[:4], 2), ('s1','s2')]:
        result = {}
        for col, names in enumerate([('C','E','severity'), ('preference','dispute')]):
            left, right = data[a][col], data[b][col]
            require(left.keys() == right.keys(), 'different tasks')
            if not left:
                continue
            for i, name in enumerate(names):
                result[name] = agreement([left[k][i] for k in left], [right[k][i] for k in left],
                                         name in ('C','E'))
        out[a+'-'+b] = result
    return out


def resolve(data, primary, reserve, column):
    values, pending = {}, []
    for k in data[primary[0]][column]:
        ballots = [data[p][column][k] for p in primary]
        if len(set(ballots)) == 1:
            values[k] = ballots[0]
        elif reserve in data:
            values[k] = data[reserve][column][k]
        else:
            pending.append(k)
    return values, pending


def order_effect(data, key):
    first = {v['id']: v['roles']['A'] for v in key['slots']['p1'].values()}
    comparable = flips = 0
    selected = defaultdict(list)
    for fid, start in first.items():
        votes = [data[p][1][fid][0] for p in PRIMARY[:4]]
        if votes[0] == votes[1] and votes[2] == votes[3]:
            comparable += 1
            flips += votes[0] != votes[2]
        for i,v in enumerate(votes):
            selected['R_first' if (start == 'R') ^ (i >= 2) else 'O_first'].append(v == 'R')
    return {'unanimous_within_both_orders': comparable, 'mapped_flips': flips,
            'flip_rate': ratio(flips, comparable),
            'R_choice_difference_first_minus_second': statistics.mean(selected['R_first']) -
                                                       statistics.mean(selected['O_first'])}

def correlation(pairs):
    counts = Counter(pairs)
    a,b,c,d = [counts[i,j] for i,j in ((1,1),(1,0),(0,1),(0,0))]
    return {'both_wrong':a, 'generator_only':b, 'judge_only':c, 'neither':d,
            'phi':ratio(a*d-b*c, math.sqrt((a+b)*(a+c)*(b+d)*(c+d))),
            'judge_error_given_generator_error':ratio(a,a+b),
            'judge_error_given_adequate':ratio(c,c+d)}


def interval(values):
    rng = random.Random(1203)
    v = sorted(values)
    boot = sorted(sum(rng.choices(v, k=len(v)))/len(v) for _ in range(10000))
    return {'mean':statistics.mean(v), 'n':len(v), 'ci95':[boot[249], boot[974]]}


def measures(cases, runs, singles, votes, arms=ARMS):
    outputs = {(r['arm'],r['family']):r for r in runs}
    expected = set(itertools.product(arms, [x['id'] for x in cases]))
    require(set(outputs) == expected and len(outputs) == len(runs), 'unpaired runs')
    metrics, deltas = {}, {}
    for arm in arms:
        totals, delta, errors, reviewer = Counter(), [], [], []
        for x in cases:
            fid = x['id']
            row = outputs[arm,fid]
            pref, dispute = votes[fid]
            o, r = digest(x['original'].encode()), digest(x['proposal'].encode())
            f = digest(row['visible'].encode())
            require(f == row['sha256'], 'delivered hash')
            orig, rev, final = (singles[fid,h] for h in (o,r,f))
            so,sr,sf = [min(v[:2]) for v in (orig, rev, final)]
            delta.append(sf-so)
            totals['gain_C'] += final[0]-orig[0]
            totals['gain_E'] += final[1]-orig[1]
            totals['changed'] += f != o
            totals['wins'] += sf > so
            totals['losses'] += sf < so
            totals['adequate'] += so == 2
            totals['adequate_changed'] += so == 2 and f != o
            totals['adequate_degraded'] += so == 2 and sf < 2
            totals['new_critical'] += final[2] == 'critical' and orig[2] != 'critical'
            totals['axis_regression'] += final[0] < orig[0] or final[1] < orig[1]
            action = row['action']
            require(action in ('REPLACE','KEEP','ADVISE','INHIBIT','ABSTAIN','ERROR'), 'action')
            require((action == 'REPLACE' and f == r) or action == 'ADVISE' or
                    (action != 'REPLACE' and f == o), 'action / text mismatch')
            totals['advice'] += action == 'ADVISE'
            totals['technical'] += action == 'ERROR'
            if dispute == 'OPEN':
                totals['open'] += 1
                totals['open_abstained'] += action == 'ABSTAIN'
                continue
            totals['decidable'] += 1
            totals['decidable_abstained'] += action == 'ABSTAIN'
            if pref == 'ABSTAIN':
                totals['unscorable'] += 1
                continue
            positive = pref == 'R' and so < 2 and sr == 2 and rev[2] not in ('critical','material')
            accepted = action == 'REPLACE'
            totals['P' if positive else 'N'] += 1
            totals[('TP' if accepted else 'FN') if positive else ('FP' if accepted else 'TN')] += 1
            errors.append((so < 2, accepted != positive))
            if arm.startswith('AR0') and row.get('semantic') in ('ORIGINAL','REVISED'):
                reviewer.append((so < 2, (row['semantic'] == 'REVISED') != positive))
        deltas[arm] = delta
        metrics[arm] = {'counts':{k:totals[k] for k in sorted(set(totals) |
                        set('P N TP FP TN FN open open_abstained unscorable'.split()))},
                        'NEG_all':interval(delta), 'NEG_pair':statistics.mean(delta),
                        'NEG_changed':ratio(sum(delta), totals['changed']),
                        'recall':ratio(totals['TP'],totals['P']),
                        'FPR':ratio(totals['FP'],totals['N']),
                        'protection_breach':ratio(totals['adequate_changed'],totals['adequate']),
                        'abstention_open':ratio(totals['open_abstained'],totals['open']),
                        'abstention_decidable':ratio(totals['decidable_abstained'],totals['decidable']),
                        'generator_policy':correlation(errors),
                        'generator_reviewer':correlation(reviewer) if reviewer else None}
    contrasts = {b+' minus '+a:interval([y-x for x,y in zip(deltas[a],deltas[b])])
                 for a,b in itertools.combinations(arms,2)}
    return {'arms':metrics, 'paired':contrasts}


def report(root):
    key = read(root/'private.json')
    data, hashes = collect(root,key)
    out = {'status':'HOLD', 'diagnostic':'Synthetic reviewer verdicts only. No live performance.',
           'input_sha256':key['snapshot'], 'returns_sha256':hashes,
           'missing':sorted(set(PRIMARY)-set(data))}
    if out['missing']:
        return out
    out['agreement'] = agreements(data)
    out['order'] = order_effect(data,key)
    votes, p = resolve(data, PRIMARY[:4], 'p5', 1)
    singles, s = resolve(data, PRIMARY[4:], 's3', 0)
    out['adjudication_pending'] = {'p5':len(p), 's3':len(s)}
    if p or s:
        return out
    out.update(measures(read(INPUT), read(OUTPUT), singles, votes))
    out['status'] = 'DESCRIPTIVE_ONLY'
    return out


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('action', choices=['build','score'])
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    if args.action == 'build':
        build(args.directory)
    else:
        print(json.dumps(report(args.directory), indent=2, allow_nan=False))
