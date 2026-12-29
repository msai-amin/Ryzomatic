"""Supplement the frozen display pass with non-overlapping, image-only proposals."""

import argparse
import json
import time

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from fallback import intersects
from formula_net import Detector, FormulaNet
from reconstruct import complete_relation


def inline_regions(proposals, displays, width):
    """Reserve the decoder budget for substantial, high-confidence expressions."""
    accepted = []
    occupied = [r["box"] for r in displays]
    for item in sorted(proposals, key=lambda r: -r["confidence"]):
        if item["kind"] != "inline" or item["confidence"] < .60:
            continue
        x, y, right, bottom = item["box"]
        if right-x < max(width*.045, 2*(bottom-y)) or bottom-y < 12:
            continue
        if any(intersects(item["box"], other) for other in occupied):
            continue
        accepted.append(item)
        occupied.append(item["box"])
        if len(accepted) == 5:
            break
    return accepted


def line_boxes(image, box):
    """Retry only well-separated bands, never arbitrary cuts through symbols."""
    left, top, right, bottom = box
    ink = np.asarray(image.crop(box).convert("L")) < 170
    rows = np.flatnonzero(ink.any(axis=1))
    if len(rows) < 24:
        return []
    bands = np.split(rows, np.where(np.diff(rows) > max(10, ink.shape[0]*.07))[0]+1)
    if not 2 <= len(bands) <= 3 or any(len(b) < 12 for b in bands):
        return []
    return [(left, max(top, top+int(b[0])-3), right, min(bottom, top+int(b[-1])+4)) for b in bands]


def supplement(image, base, detector, decoder):
    regions = list(base["regions"])
    drafts = list(base["math"])
    proposals = detector(image)
    inline = inline_regions(proposals, regions, image.width)
    for region in inline:
        text, status = decoder.decode(image.crop(region["box"]))
        regions.append(dict(region, stop=status))
        drafts.append(text)

    # Do not add competing readings of a completed display. If a truncated
    # crop splits, require every line to stand on its own or abstain.
    for i, region in enumerate(base["regions"]):
        if region["stop"] != "limit":
            continue
        boxes = line_boxes(image, region["box"])
        if not boxes:
            continue
        parts = [decoder.decode(image.crop(b)) for b in boxes]
        if all(status == "end" and complete_relation(text) for text, status in parts):
            for box, (text, status) in zip(boxes, parts, strict=True):
                regions.append(dict(box=box, kind="line", stop=status, parent=i))
                drafts.append(text)
    return regions, drafts


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    detector, decoder = Detector(), FormulaNet()
    for group in ("old_scans_math", "arxiv_math"):
        target = ROOT / "segmented" / group
        target.mkdir(parents=True, exist_ok=True)
        for path in sorted((ROOT / "input" / group).glob("*.pdf.json")):
            page, fingerprint = load_page(path)
            base = json.loads((ROOT / "detected" / group / path.name).read_bytes())
            if base["fingerprint"] != fingerprint or base["digest"] != page["digest"]:
                raise ValueError(f"Stale display crops: {path}")
            if args.only_new and (target / path.name).exists():
                if json.loads((target / path.name).read_bytes())["fingerprint"] != fingerprint:
                    raise ValueError(f"Stale segmented crops: {path}")
                continue
            image = Image.open(path.with_suffix(".png")).convert("RGB")
            start = time.perf_counter()
            regions, drafts = supplement(image, base, detector, decoder)
            added = sum(r["kind"] == "inline" for r in regions)
            result = dict(base, regions=regions, math=drafts, inline=base["inline"]-added,
                          seconds=base["seconds"]+time.perf_counter()-start)
            (target / path.name).write_text(json.dumps(result, allow_nan=False))
            print(path.name, added, "inline", len(regions)-len(base["regions"])-added, "lines", flush=True)


if __name__ == "__main__":
    main()
