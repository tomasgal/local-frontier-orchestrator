"""Build the standalone Windows kit from a preverified wheel."""
from hashlib import sha256
from pathlib import Path
import sys
from zipfile import ZipFile, ZipInfo

root = Path(__file__).resolve().parent
wheel, output = map(Path, sys.argv[1:])
files = {p.name: p.read_bytes().replace(b'\r\n', b'\n') for p in [
    root/'service.py', root/'native.py', root/'index.html', root/'requirements.txt',
    root/'config.example.json', root.parent/'LICENSE',
    *(root.parent/'docs'/name for name in ('KKM-INSTALL.md', 'KKM-EXTENSIONS.md',
                                           'OFFLINE-KNOWLEDGE-SETUP.md'))]}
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
