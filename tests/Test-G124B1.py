"""B.1 offline checks. The network is disabled and the only counts are local."""
import importlib.util
from pathlib import Path
import sys
import tempfile
from unittest.mock import patch
import zipfile
from tokenizers import Tokenizer

ROOT=Path(__file__).resolve().parents[1]
DEV=ROOT.parent
HERE=ROOT/'research/g2/G124B1'
sys.path[:0]=[str(HERE),str(HERE.parent)]
import build_core as build
import AnalyzeG124A as a
from pressure import budget,require

archive=build.OUT/'G12.4-B.1.zip'
require(build.sha(archive.read_bytes())==archive.with_suffix('.zip.sha256').read_text().split()[0],'archive pin')
reference,_=build.compile_revision()
require(len(a.labels())==8,'frozen gold')
for name in ['private-map.csv','G12.4-B.zip','HANDOFF.md','G12.4-B.zip.sha256']:
    require((build.OLD/name).read_bytes()==(DEV/'G12.4-B-Core'/name).read_bytes(),'old copy changed')
tok=Tokenizer.from_file(str(DEV/'G124B1-tokenizer.json'))


def reject(fn,*args):
    try:
        fn(*args)
    except ValueError:
        return
    raise AssertionError('unsafe condition accepted')


def test(temp):
    with zipfile.ZipFile(archive) as z:
        require(len(z.namelist())==10 and set(z.namelist())==set(reference),'membership')
        for n in z.namelist():
            data=z.read(n)
            if n not in ('routing.json','manifest.json'):
                require(data==reference[n],'package drift')
            (temp/n).write_bytes(data)
    sys.path.insert(0,str(temp))
    spec=importlib.util.spec_from_file_location('revised',temp/'run.py')
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    e=module.e
    jobs,route=e.verify()
    cells=a.read(build.OUT/'private-map.csv')
    templates=a.read(HERE/'outcomes-template.csv')
    require(len(cells)==len(templates)==96,'mapping length')
    for cell,t in zip(cells,templates):
        i=int(cell['slot'])-1
        require(cell['cell_id'] in route[i]['cells'] and
                e.sha(jobs[i])==t['job_sha256']==cell['job_sha256'],'join')
    require(len({x['job_sha256'] for x in cells if x['cell'].startswith('M')})==44,'control budget')
    # Simulate the pinned render locally, using no real backend or generation.
    def local(port,path,data=None):
        if path=='/tokenize':
            return dict(tokens=tok.encode(data['content'],add_special_tokens=True).ids)
        require(path=='/api/chat' and data['_debug_render_only'],'generation prohibited')
        return dict(model=e.MODEL,_debug_info=dict(rendered_template=build.render(data['messages'])))
    with patch.object(e,'local',local),patch.object(e,'runner',return_value=12001),patch.object(
        e,'resident',return_value={}),patch.object(e,'backend'),patch.object(e,'live') as live:
        e.prepare(jobs,route,12000)
        module.prove(jobs,route,12000)
        module.live(jobs,route,12000)
        live.assert_called_once()
        data=e.read_preflight(route)
        proof=e.parse((temp/'preflight/capacity-b1.json').read_bytes())
        require(len(proof['checks'])==6,'proof')
        for entry in proof['checks']:
            require(entry['full']+256>8192 and entry['full']+1280<=16384 and
                    entry['short']+1280<=8192<entry['next_older']+1280,'pressure')
        for cell in cells:
            require(data['checks'][cell['job_sha256']]['tokens']==int(cell['compat_tokens']),'count parity')
        # Force pressure failure, change the suffix, or break the proof.
        counts={k:v['tokens'] for k,v in data['checks'].items()}
        link=next(v for v in route if 'full_twin' in v)
        i=link['slot']-1
        edited=list(jobs)
        changed=e.parse(jobs[i])
        packet=e.parse(changed['messages'][1]['content'])
        packet['history'].pop(1)
        changed['messages'][1]['content']=e.encode(packet).decode()
        edited[i]=e.encode(changed)
        reject(budget,edited,route,counts,lambda k,c:counts[k])
        reject(budget,jobs,route,counts,lambda k,c:min(counts[k],6800))
        counts[link['full_twin']]=5000
        reject(budget,jobs,route,counts,lambda k,c:counts[k])
        proof['checks'][0]['full']=0
        (temp/'preflight/capacity-b1.json').write_bytes(e.encode(proof))
        reject(module.live,jobs,route,12000)
        live.assert_called_once()
    print('PASS: archive parity, 96 cells, 50 wire bodies, 6 strict pressure contrasts, no real backend.')


with tempfile.TemporaryDirectory(dir=DEV) as work, patch('socket.socket.connect',side_effect=AssertionError('network')):
    test(Path(work))
