"""Build a single-file Windows launcher. The Python source stays readable."""
from pathlib import Path

root = Path(__file__).resolve().parent
stub = (root / 'windows.stub').read_text(encoding='ascii')
source = (root / 'app.py').read_text(encoding='utf-8')
payload = stub + source
compile(payload.split('\n', 1)[1], 'JustRun.cmd', 'exec')
assert max(map(len, stub.splitlines())) < 8000
(root / 'JustRun.cmd').write_bytes(payload.replace('\n', '\r\n').encode('utf-8'))
