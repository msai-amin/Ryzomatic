"""Score only frozen, fully automatic raster proposals, never supplied crops."""

import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from decimal_ocr import confirm, crop, interpreted, separator
from physical_scans import boxes, stage
from scientific_grid import inkmap, reconstruct


def references():
    def pinned(name, digest):
        raw = Path(__file__).with_name(name).read_bytes()
        if hashlib.sha256(raw).hexdigest() != digest:
            raise ValueError("Changed numeric references")
        return json.loads(raw)
    dev = pinned("physical-scans.json", "dd59856f2d77ae1409851c79411d475f428d522d55a74539ad926ab59d12bbde")
    dev.append(pinned("numeric-holdout.json", "34434bc19af458f2879df3b25b57f05c0e16baf8e20e96360001a252ba695dab"))
    validation = pinned("numeric-blind.json", "7c7f939e4906f75b514b24be294f6edaf59c044a8e661ede0f0e5c59f8ba2ad6")
    if validation["sha256"] in {p["sha256"] for p in dev}:
        raise ValueError("Document overlap")
    return dev, validation


def validated(paper, previous=None):
    name = Path(paper["source"]).name
    base = ROOT/"physical/.build/930"
    path = base/"p1-eval/input/natural"/(name+".json")
    page, key = load_page(path)
    if previous and (previous["source"] != paper["sha256"] or previous["fingerprint"] != key):
        raise ValueError("Changed physical OCR comparator")
    if (hashlib.sha256((ROOT/name).read_bytes()).hexdigest() != paper["sha256"]
            or hashlib.sha256((base/"independent/natural"/name).read_bytes()).hexdigest() != page["digest"]):
        raise ValueError("Changed source or image-only input")
    trial = json.loads((ROOT/"numeric"/path.name).read_bytes())
    png = path.with_suffix(".png")
    return validate_trial(png, trial)


def validate_trial(png, trial, detector=reconstruct):
    image = Image.open(png).convert("L")
    ink = inkmap(image)
    grids = list(detector(image))
    if (trial["raster"] != hashlib.sha256(png.read_bytes()).hexdigest()
            or trial["grids"] != [dict(g, edges=list(g["edges"])) for g in grids]
            or not trial["review_only"]):
        raise ValueError("Stale automatic grid")
    expected = ((g,i,j,m) for g,grid in enumerate(grids) for i,row in enumerate(grid["rows"])
                for j,m in enumerate(row) if m and m[1] >= 3 and m[3]+3 <= image.height)
    for (g,i,j,m), cell in zip(expected, trial["cells"], strict=True):
        if ((cell["grid"],cell["row"],cell["column"],cell["box"]) != (g,i,j,m)
                or cell["rect"] != crop(grids[g]["edges"], j, m, 3)):
            raise ValueError("Untraceable grid position")
        x,y,r,b = m
        point = separator(np.asarray(image.crop(m)), ink[y:b,x:r])
        literal = interpreted(cell["vision"],cell.get("retry"),point)
        if (literal != cell["literal"] or cell["dot"] != (list(point) if point else None)
                or cell["supported"] != confirm(literal, point, cell.get("digits", []))):
            raise ValueError("Unsupported number")
    return trial, image.size


def score_block(paper, size, cells):
    width = len(paper["columns"])-1
    truth = [v for row in paper["reference"] for v in row.split()]
    if any(len(row.split()) != width for row in paper["reference"]):
        raise ValueError("Incomplete visual reference")
    offsets = set()
    slots, counts = [], Counter()
    for k, (ref, bounds) in enumerate(zip(truth, boxes(paper,size), strict=True)):
        i,j = divmod(k,width)
        l,t,r,b = bounds
        hits = [c for c in cells if l*2 <= sum(c["box"][::2]) < r*2
                and t*2 <= sum(c["box"][1::2]) < b*2]
        state = "missing"
        if len(hits) > 1:
            state = "ambiguous"
        elif hits:
            match, = hits
            x,y,right,bottom = match["box"]
            offsets.add((match["grid"],match["row"]-i,match["column"]-j))
            if not (l-3 <= x and t-3 <= y and right <= r+3 and bottom <= b+3):
                state = "crossing"
            elif match["supported"]:
                state = "correct" if ref == match["literal"] else "wrong"
        if ref == "-":
            state = "blank" if not hits else "occupied"
        if ref == "?":
            state = "unscored" if hits else "unscored_missing"
        counts[state] += 1
        slots.append(dict(row=i, column=j, expected=ref, bounds=bounds, result=state, cells=hits))
    # Geometry alone is not sufficient: each reviewed block must occupy
    # consecutive rows and columns in one inferred grid, up to translation.
    return dict(counts=counts, offsets=sorted(offsets), slots=slots,
                blocked=len(offsets) != 1 or any(k not in ("correct","blank") for k in counts))


def main():
    dev, holdout = references()
    if "--stage-validation" in sys.argv:
        stage(dev[-1])
        stage(holdout)
        return
    previous = json.loads((ROOT/"physical-checkpoint.json").read_bytes())["pages"]
    reports = []
    for paper, old in zip([*dev, holdout], [*previous, None, None], strict=True):
        trial, size = validated(paper, old)
        report = score_block(paper, size, trial["cells"])
        if old:
            lost = [i for i,(a,b) in enumerate(zip(old["slots"],report["slots"],strict=True))
                    if a["grid"] == b["expected"] and b["result"] != "correct"]
            report["lost"] = lost
            report["blocked"] |= bool(lost)
        report.update(source=paper["sha256"], validation=paper is holdout, raster=trial["raster"])
        print(paper["sha256"][:8], report["counts"], report["offsets"], "blocked", report["blocked"])
        reports.append(report)
    (ROOT/"numeric-checkpoint.json").write_text(json.dumps(
        dict(pages=reports, review_only=True),indent=2,allow_nan=False)+"\n")
    if "--check" in sys.argv and any(item["blocked"] for item in reports):
        raise SystemExit("Incomplete numeric grids")


if __name__ == "__main__":
    main()
