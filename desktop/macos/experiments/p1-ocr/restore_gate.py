"""Paired physical-page and simulated fade tests. No supplied cell crops."""

import argparse
import hashlib
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from decimal_ocr import recognize
from numeric_gate import references, score_block, validate_trial, validated
from physical_scans import stage
from scan_restore import flatten, replay, retries


OUT = ROOT/"restoration"
FRESH = OUT/".build/930"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def documents():
    dev, former = references()
    controls = [*dev, former]
    path = Path(__file__).with_name("restore-holdout.json")
    if digest(path) != "ca4a24d6e472cb35a8b9b6a6c4462c2e1bc17ea85825d7627803d2817b434033":
        raise ValueError("Changed restoration references")
    fresh = json.loads(path.read_bytes())
    for paper in fresh:
        if (len(paper["rows"]) != 1+len(paper["reference"])
                or any(len(r.split()) != len(paper["columns"])-1 for r in paper["reference"])):
            raise ValueError("Incomplete holdout block")
    keys = [p["sha256"] for p in controls+fresh]
    keys += [p["reference_sha256"] for p in fresh if "reference_sha256" in p]
    if len(keys) != len(set(keys)):
        raise ValueError("Overlapping scans")
    return controls, fresh


def shadow(gray):
    # Synthetic control, not another independent document. Keep the original
    # geometry and deliberately suppress ink below the usual adaptive cut.
    x = np.linspace(0,1,gray.shape[1],dtype=np.float32)
    paper = 202 - 90*np.exp(-12*(x-.15)**2)
    blur = cv2.GaussianBlur(gray,(5,5),.65)
    return (paper-(255.-blur.astype(np.float32))*.18).round().astype(np.uint8)


def source(paper, fresh, previous, directory=FRESH):
    name = Path(paper["source"]).name
    if not fresh:
        baseline, _ = validated(paper,previous)
        return ROOT/"physical/.build/930/p1-eval/input/natural"/(name+".png"), baseline
    page = directory/"p1-eval/input/natural"/(name+".json")
    scan, _ = load_page(page)
    if (digest(ROOT/name) != paper["sha256"]
            or digest(directory/"independent/natural"/name) != scan["digest"]):
        raise ValueError("Changed holdout scan")
    return page.with_suffix(".png"), None


def derived(path, array, run):
    if run:
        Image.fromarray(array).save(path)
    if not np.array_equal(np.asarray(Image.open(path)), array):
        raise ValueError("Changed derived raster")
    return path


def restored(png, baseline, simulate, run, out=OUT):
    # Inference never receives a reference or expected position. Page-wide
    # normalization can only run if there is no original detected block.
    prefix = ("fade-" if simulate else "scan-")+png.stem
    record = out/(prefix+".json")
    if simulate:
        gray = np.asarray(Image.open(png).convert("L"))
        png = derived(out/(prefix+".png"), shadow(gray), run)
        baseline = None
    if run:
        before = baseline or recognize(png)
        trial = dict(before=before, review_only=True)
    else:
        trial = json.loads(record.read_bytes())
        before = trial["before"]
        if not trial["review_only"] or (baseline and baseline != before):
            raise ValueError("Changed comparator")
    original = png
    if not before["grids"]:
        flat = flatten(np.asarray(Image.open(png).convert("L")))
        if flat is not None:
            png = derived(out/(prefix+"-flat.png"),flat,run)
            if run:
                trial["flat"] = recognize(png)
            elif "flat" not in trial:
                raise ValueError("Missing page retry")
    if ("flat" in trial) != (png != original):
        raise ValueError("Unexpected page retry")
    if run:
        trial["attempts"] = retries(png,trial.get("flat",before))
        record.write_text(json.dumps(trial,allow_nan=False)+"\n")
        # JSON stores coordinate tuples as lists. Replay the persisted evidence.
        trial = json.loads(record.read_bytes())
        before = trial["before"]
    candidate = trial.get("flat",before)
    if "flat" in trial:
        validate_trial(original,before)
    _, size = validate_trial(png,candidate)
    gray = np.asarray(Image.open(png).convert("L"))
    cells = replay(gray,candidate,trial["attempts"])
    return size, before["cells"], cells, png, trial["attempts"]


def evaluate(png, baseline, simulate, run):
    return restored(png,baseline,simulate,run)[:3]


def compare(paper, size, before, cells):
    old = score_block(paper,size,before)
    new = score_block(paper,size,cells)
    lost, gained, unsupported = [], [], []
    for i,(a,b) in enumerate(zip(old["slots"],new["slots"],strict=True)):
        if a["result"] == "correct" and b["result"] != "correct":
            lost.append(i)
        if a["result"] != "correct" and b["result"] == "correct":
            gained.append(i)
        if b["expected"] in ("-","?") and any(c["supported"] for c in b["cells"]):
            unsupported.append(i)
    new.update(previous=old["counts"], lost=lost, gained=gained, unverifiable=unsupported)
    new["blocked"] |= bool(lost or unsupported)
    return new


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--stage",action="store_true")
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    controls,fresh = documents()
    OUT.mkdir(exist_ok=True)
    if args.stage:
        for paper in fresh:
            stage(paper,OUT)
        return
    previous = json.loads((ROOT/"physical-checkpoint.json").read_bytes())["pages"]
    if len(previous) != 2:
        raise ValueError("Expected both original grid controls")
    reports = []
    for i,paper in enumerate(controls+fresh):
        holdout = i >= len(controls)
        png, baseline = source(paper,holdout,previous[i] if i < len(previous) else None)
        for simulate in (False,True):
            result = compare(paper,*evaluate(png,baseline,simulate,args.run))
            result.update(source=paper["sha256"], fresh=holdout, simulated=simulate)
            reports.append(result)
            print(png.stem,"fade" if simulate else "real",result["previous"],"->",result["counts"],
                  "lost",result["lost"],"unverifiable",result["unverifiable"],
                  "offsets",result["offsets"],"blocked",result["blocked"],flush=True)
    blocked = any(r["blocked"] for r in reports)
    (OUT/"checkpoint.json").write_text(json.dumps(
        dict(pages=reports,review_only=True,blocked=blocked),indent=2,allow_nan=False)+"\n")
    if args.check and blocked:
        raise SystemExit("Incomplete restoration evidence")


if __name__ == "__main__":
    main()
