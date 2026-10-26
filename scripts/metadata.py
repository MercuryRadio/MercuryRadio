"""Read the Apple app/service versions without build dependencies."""
from pathlib import Path
import json
ROOT = Path(__file__).resolve().parents[1]
def versions():
    return json.loads((ROOT / 'versions/apple.json').read_text())
if __name__ == '__main__':
    print(json.dumps(versions(), indent=2))
