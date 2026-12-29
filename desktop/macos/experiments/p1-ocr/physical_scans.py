"""Frozen physical-scan evaluation. No native text from the archive PDFs."""

import hashlib
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

from PIL import Image

from artifacts import ROOT, load_page
from neighbor_bands import check_text, single_line
from predict import Tables
from raster_review import line_text, vision


def stage(paper):
    source = ROOT/Path(paper["source"]).name
    if hashlib.sha256(source.read_bytes()).hexdigest() != paper["sha256"]:
        raise ValueError("Changed archive scan")
    n = paper["page"]
    out = ROOT/"physical"
    folder = out/".build/930/independent/natural"
    folder.mkdir(parents=True, exist_ok=True)
    pdf = folder/source.name
    subprocess.run(["gs", "-q", "-dBATCH", "-dNOPAUSE", "-dSAFER", "-sDEVICE=pdfimage24",
                    "-r400", f"-dFirstPage={n}", f"-dLastPage={n}", f"-sOutputFile={pdf}", str(source)],
                   check=True)
    subprocess.run([str((ROOT/"export-scans").resolve()), "--natural", source.name], cwd=out, check=True)
    return out/".build/930/p1-eval/input/natural"/(source.name+".json")


def predict(model, path):
    scan, key = load_page(path)
    with Image.open(path.with_suffix(".png")) as image:
        result = model(image.convert("RGB"), scan)
        result["size"] = image.size
    result.update(tokens=scan["tokens"], fingerprint=key, digest=scan["digest"])
    return result


def boxes(paper, size):
    scale = max(size)/paper["scale"]
    xs, ys = paper["columns"], paper["rows"]
    for top, bottom in zip(ys, ys[1:]):
        for x, right in zip(xs, xs[1:]):
            shift = ((x+right)/2-xs[0])*paper["slope"]
            yield [round(v*scale) for v in (x, top+shift, right, bottom+shift)]


def decimal_space(value):
    # Secondary diagnostic only: never substitute dots, digits or signs.
    if value and re.fullmatch(r"[0-9]*\. +[0-9]+", value):
        return value.replace(" ", "")
    return value


def readings(tokens, bounds):
    # Count by physical slot, not by membership in a bag of values.
    x, y, right, bottom = bounds
    found = []
    for token in tokens:
        if not token:
            continue
        l, t, r, b = token["box"]
        if x <= (l+r)/2 < right and y <= (t+b)/2 < bottom:
            if l < x-(right-x)*.2 or r > right+(right-x)*.2:
                return None
            found.append((l, token["text"]))
    return "".join(value for _, value in sorted(found)).replace(" ", "") or None


def evaluate(paper, path, trial):
    bounds = list(boxes(paper, trial["size"]))
    image = path.with_suffix(".png")
    # A separate upper-bound diagnostic, never fed back into page inference.
    rects = [[x+2,y,r-2,b] for x,y,r,b in bounds]
    local = vision(image, rects)
    gray = Image.open(image).convert("L")
    candidates = []
    for box, rect, observation in zip(bounds, rects, local, strict=True):
        v = line_text(observation)
        t = single_line(gray.crop(rect))
        grids = [readings([cell for row in g for cell in row],box) for g in trial["grids"]]
        nonempty = [r for r in grids if r]
        agreed = v if v and check_text(v,v,[t]) else None
        candidates.append(dict(box=box, page=readings(trial["tokens"], box),
                               grid=nonempty[0] if len(nonempty)==1 else None,
                               supplied=v, consensus=agreed, decimal=decimal_space(v),
                               decimal_consensus=decimal_space(agreed)))
    references = [s for row in paper["reference"] for s in row.split()]
    stats = {k: Counter() for k in ("page","grid","supplied","consensus","decimal","decimal_consensus")}
    for ref, slot in zip(references, candidates, strict=True):
        for mode, counts in stats.items():
            observed = slot[mode]
            counts["correct" if observed == ref else "wrong" if observed else "missing"] += 1
    print(path.stem, len(references), stats, flush=True)
    return dict(source=paper["sha256"], fingerprint=trial["fingerprint"], scores=stats, slots=candidates)


if __name__ == "__main__":
    papers = json.loads(Path(__file__).with_name("physical-scans.json").read_bytes())
    paths = [stage(p) for p in papers]
    model = Tables()
    trials = [predict(model, path) for path in paths]
    results = [evaluate(p, path, trial) for p,path,trial in zip(papers,paths,trials,strict=True)]
    blocked = any(p["scores"][k]["wrong"] or p["scores"][k]["missing"] for p in results
                  for k in ("grid","consensus"))
    (ROOT/"physical-checkpoint.json").write_text(json.dumps(
        dict(pages=results, blocked=blocked, review_only=True),indent=2,allow_nan=False)+"\n")
    if "--check" in sys.argv and blocked:
        raise SystemExit("Unverified physical scan positions")
