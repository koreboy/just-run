"""Build a Python desktop archive with only the launcher inside."""
from pathlib import Path
import tempfile
import zipapp

base = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory() as folder:
    Path(folder, "__main__.py").write_bytes((base / "app.py").read_bytes())
    zipapp.create_archive(folder, target=base / "JustRun.pyzw",
                          interpreter="/usr/bin/env python3", compressed=True)
