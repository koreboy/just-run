from pathlib import Path
import sys

print("Just Run sample OK")
print("Virtual environment:", sys.prefix != sys.base_prefix)
print("Manifest:", Path("requirements.txt").is_file())
