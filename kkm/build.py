"""Build a source kit, optionally with a local wheel for private offline use."""
from hashlib import sha256
from pathlib import Path
import sys
from zipfile import ZipFile, ZipInfo

root = Path(__file__).resolve().parent
if len(sys.argv) not in (2, 3):
    raise SystemExit('build.py [local-wheel] output.zip')
output = Path(sys.argv[-1])
files = {p.name: p.read_bytes().replace(b'\r\n', b'\n') for p in [
    root/'service.py', root/'native.py', root.parent/'src'/'kkm_evidence.py', root/'index.html', root/'requirements.txt',
    root/'config.example.json', root.parent/'LICENSE', root.parent/'NOTICE',
    root.parent/'LICENSING.md', root.parent/'THIRD_PARTY_NOTICES.md',
    *(root.parent/'docs'/name for name in ('KKM-INSTALL.md', 'KKM-EXTENSIONS.md',
                                           'OFFLINE-KNOWLEDGE-SETUP.md'))]}
if len(sys.argv) == 3:
    wheel = Path(sys.argv[1])
    data = wheel.read_bytes()
    if (wheel.name != 'libzim-4.1.0-cp311-abi3-win_amd64.whl' or
            files['requirements.txt'].decode().strip() != 'libzim==4.1.0 --hash=sha256:' + sha256(data).hexdigest()):
        raise SystemExit('Wheel name or digest mismatch')
    files['wheels/' + wheel.name] = data
files['SHA256SUMS'] = ''.join(f'{sha256(v).hexdigest()}  {k}\n' for k, v in sorted(files.items())).encode()
with ZipFile(output, 'x') as kit:
    for name, content in sorted(files.items()):
        kit.writestr(ZipInfo(name), content)
print(sha256(output.read_bytes()).hexdigest())
