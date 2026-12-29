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


def evidence(page, grids, candidate):
    raw = page["text"].encode("utf-16-le")
    tokens = {t["start"]: t for t in page["tokens"]}
    count = 0
    for grid in grids:
        for row in grid:
            for token in row:
                if token is None:
                    continue
                left, top, right, bottom = token["box"]
                a, b = 2*token["start"], 2*token["end"]
                if not (0 <= a < b <= len(raw) and left < right and top < bottom
                        and raw[a:b] == token["text"].encode("utf-16-le")
                        and (not candidate or tokens.get(token["start"]) == token)):
                    raise ValueError("Untraceable cell")
                count += 1
    return count
