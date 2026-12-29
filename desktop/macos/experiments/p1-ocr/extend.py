"""Image-only second pass for long, multiline and wide mathematics."""

import argparse
import json
import time

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from fallback import intersects
from formula_net import Detector, FormulaNet
from reconstruct import complete_relation


def bands(image, box):
    x, y, right, bottom = box
    gray = np.asarray(image.crop(box).convert("L"))
    rows = np.flatnonzero((gray < 170).any(axis=1))
    if len(rows) < 24:
        return []
    # Bound the gap in source pixels so tall systems do not suppress
    # their own line breaks. A detached rule or tiny band vetoes the cut.
    gap = max(9, min(22, round((bottom-y)*.045)))
    chunks = np.split(rows, np.where(np.diff(rows) > gap)[0]+1)
    if not 2 <= len(chunks) <= 12 or any(len(chunk) < 12 for chunk in chunks):
        return []
    return [(x, max(y, y+int(b[0])-3), right, min(bottom, y+int(b[-1])+4)) for b in chunks]


def wide_regions(proposals, existing, width):
    occupied = [region["box"] for region in existing]
    ranked = []
    for p in proposals:
        x, y, end, bottom = p["box"]
        if p["kind"] != "inline" or p["confidence"] < .55 or bottom-y < 12:
            continue
        if end-x >= max(.08*width, 3*(bottom-y)):
            ranked.append(((end-x)*p["confidence"], p))
    accepted = []
    for _, item in sorted(ranked, key=lambda pair: -pair[0]):
        if any(intersects(item["box"], box) for box in occupied):
            continue
        accepted.append(item)
        occupied.append(item["box"])
        if len(accepted) == 4:
            break
    return accepted


def retry(image, box, decoder):
    lines = []
    for line in bands(image, box):
        text, stop = decoder.decode(image.crop(line))
        if stop != "end" or not complete_relation(text):
            break
        lines.append({"box": line, "raw": text})
    else:
        if lines:
            return {"method": "lines", "lines": lines, "stop": "end"}
    # Continuations and stacked fractions are not independent relations.
    # Never return a successful prefix when one or more lines failed.
    text, stop = decoder.decode(image.crop(box), max_tokens=512)
    return {"method": "long", "raw": text, "stop": stop}


def extend(image, base, detector, decoder):
    parents = {r["parent"] for r in base["regions"] if "parent" in r}
    recovered = []
    for i, region in enumerate(base["regions"]):
        if region["stop"] == "limit" and i not in parents:
            recovered.append(dict(index=i, **retry(image, region["box"], decoder)))
    expanded = []
    for item in wide_regions(detector(image), base["regions"], image.width):
        raw, stop = decoder.decode(image.crop(item["box"]))
        expanded.append(dict(item, raw=raw, stop=stop))
    return dict(recovered=recovered, wide=expanded)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    detector, decoder = Detector(), FormulaNet()
    for group in ("old_scans_math", "arxiv_math"):
        target = ROOT / "extended" / group
        target.mkdir(parents=True, exist_ok=True)
        paths = sorted((ROOT / "input" / group).glob("*.pdf.json"))
        if not paths:
            raise ValueError(f"Missing inputs: {group}")
        for path in paths:
            page, fingerprint = load_page(path)
            base = json.loads((ROOT / "segmented" / group / path.name).read_bytes())
            if base["fingerprint"] != fingerprint or base["digest"] != page["digest"]:
                raise ValueError(f"Stale segmentation: {path}")
            if args.only_new and (target / path.name).exists():
                prior = json.loads((target / path.name).read_bytes())
                if prior["fingerprint"] != fingerprint or prior["digest"] != page["digest"]:
                    raise ValueError(f"Stale extension: {path}")
                continue
            image = Image.open(path.with_suffix(".png")).convert("RGB")
            start = time.perf_counter()
            result = extend(image, base, detector, decoder)
            result.update(fingerprint=fingerprint, digest=page["digest"], seconds=time.perf_counter()-start)
            (target / path.name).write_text(json.dumps(result, allow_nan=False))
            print(path.name, len(result["wide"]), "wide", len(result["recovered"]), "retries", flush=True)


if __name__ == "__main__":
    main()
