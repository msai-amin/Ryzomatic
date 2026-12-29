import hashlib
import json
from pathlib import Path

ROOT = Path(".build/930/p1-eval")


def load_page(path):
    # Re-exporting the same PDF can change its OCR coordinates. Bind predictions
    # to the exact input as well as to the original PDF digest.
    metadata = path.read_bytes()
    digest = hashlib.sha256(metadata)
    digest.update(path.with_suffix(".png").read_bytes())
    return json.loads(metadata), digest.hexdigest()
