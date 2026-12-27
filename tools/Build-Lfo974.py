"""Create the runtime archive from exact committed blobs, independent of checkout EOLs."""
from hashlib import sha256
from pathlib import Path
import re
import subprocess
import sys
from zipfile import ZipFile, ZipInfo

source, dest = sys.argv[1:]
if not re.fullmatch('[0-9a-f]{40}', source):
    raise SystemExit('Expected full source commit')
paths = ['src', 'config', 'launch', 'policy', 'schema/L4Observations.surql',
         'schema/p143-routing-register-v1.sql', 'schema/p143b-routing-calibration-v1.sql',
         'LICENSE', 'NOTICE', 'LICENSING.md', 'THIRD_PARTY_NOTICES.md',
         'LFO.ps1', 'lfo-config.ps1', 'lfo-config.cmd', 'shi.ps1', 'install/Install-LFO.ps1',
         'tests/Test-LfoL4Recording.ps1', 'tests/Invoke-LfoL4I1Walkthrough.ps1',
         'docs/OFFLINE-KNOWLEDGE-SETUP.md', 'docs/KKM-EXTENSIONS.md', 'docs/KKM-INSTALL.md']
def git(*args):
    return subprocess.check_output(['git', *args])

tree = git('ls-tree', '-r', '-z', source, '--', *paths)
files = {}
with subprocess.Popen(['git', 'cat-file', '--batch'], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as cat:
    for row in tree.rstrip(b'\0').split(b'\0'):
        head, name = row.decode().split('\t')
        mode, kind, oid = head.split()
        if kind != 'blob' or mode not in ('100644', '100755'):
            raise ValueError(name)
        cat.stdin.write(oid.encode()+b'\n')
        cat.stdin.flush()
        length = int(cat.stdout.readline().split()[2])
        files[name] = cat.stdout.read(length)
        if cat.stdout.read(1) != b'\n':
            raise ValueError(name)
    cat.stdin.close()
if cat.returncode or any(not any(f == p or f.startswith(p+'/') for f in files) for p in paths):
    raise SystemExit('Incomplete source')
with ZipFile(dest, 'x') as out:
    for name in sorted(files):
        out.writestr(ZipInfo(name), files[name])
print(sha256(Path(dest).read_bytes()).hexdigest())
