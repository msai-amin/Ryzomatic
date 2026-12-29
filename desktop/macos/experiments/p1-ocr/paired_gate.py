"""Check row placement and literal evidence separately, on unchanged controls."""

import argparse
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from decimal_ocr import recognize
from micro_digits import retry
from numeric_gate import validate_trial
from paired_rows import reconstruct_pairs
from physical_scans import stage
from restore_gate import FRESH, compare, derived, digest, documents, restored, source
from scan_restore import replay, retries


PAIRS = ROOT/"paired"


def split():
    original, seen = documents()
    path = Path(__file__).with_name("paired-holdout.json")
    if digest(path) != "77ef15f3c6f5801a7930a7480f6afc973c9fa720cfdba2b5cb498309dc3d843c":
        raise ValueError("Changed paired references")
    fresh = json.loads(path.read_bytes())
    keys = [p["sha256"] for p in original+seen+fresh]
    keys += [p["reference_sha256"] for p in seen if "reference_sha256" in p]
    if len(set(keys)) != len(keys):
        raise ValueError("Overlapping scans")
    # The viscosity reference is unchanged: each weighing has two printed lines.
    for paper in seen:
        if paper["sha256"] == "5d4668028d546e26988d90532174283b736b8c5ad742a7511bf9f078c1c81ac3":
            paper["pair_starts"] = list(range(0,22,2))
    return original,seen,fresh


def pixelate(gray):
    h,w = gray.shape
    reduced = cv2.resize(gray,None,fx=.4,fy=.4,interpolation=cv2.INTER_AREA)
    binary = cv2.threshold(reduced,0,255,cv2.THRESH_BINARY+cv2.THRESH_OTSU)[1]
    return cv2.resize(binary,(w,h),interpolation=cv2.INTER_NEAREST)


def candidate(png, before, attempts, record, run):
    # Preserve every baseline cell, even unsupported ones. Only a page
    # with no prior grid can take the alternative reconstruction path.
    if run:
        saved = dict(raster=digest(png),review_only=True)
        if not before:
            trial = recognize(png,reconstruct_pairs)
            saved.update(paired=trial,first=retries(png,trial))
            saved = json.loads(json.dumps(saved,allow_nan=False))
    else:
        saved = json.loads(record.read_bytes())
    if (saved["raster"] != digest(png) or not saved["review_only"]
            or ("paired" in saved) != (not before)):
        raise ValueError("Changed paired comparator")
    gray = np.asarray(Image.open(png).convert("L"))
    cells = before
    if not before:
        trial = saved["paired"]
        validate_trial(png,trial,reconstruct_pairs)
        attempts = saved["first"]
        cells = replay(gray,trial,attempts)
    if run:
        _,saved["micro"] = retry(gray,cells,attempts)
        record.write_text(json.dumps(saved,allow_nan=False)+"\n")
        saved = json.loads(record.read_bytes())
    return retry(gray,cells,attempts,saved["micro"])[0]


def located(slot):
    if slot["expected"] == "-":
        return slot["result"] == "blank"
    if len(slot["cells"]) != 1:
        return False
    l,t,r,b = slot["bounds"]
    x,y,z,d = slot["cells"][0]["box"]
    return l-3 <= x and t-3 <= y and z <= r+3 and d <= b+3


def score(paper, size, before, cells):
    report = compare(paper,size,before,cells)
    aligned = len(report["offsets"]) == 1
    printed = [s for s in report["slots"] if s["expected"] not in ("-","?")]
    report["regions"] = sum(located(s) for s in printed)
    report["values"] = len(printed)
    pairs = []
    for start in paper.get("pair_starts",[]):
        slots = [s for s in report["slots"] if start <= s["row"] <= start+1]
        if len(slots) != 2*(len(paper["columns"])-1):
            raise ValueError("Incomplete pair")
        placed = aligned and all(located(s) for s in slots)
        exact = placed and all(s["result"] in ("correct","blank") for s in slots)
        pairs.append(dict(start=start,placed=placed,exact=exact))
    report["pairs"] = pairs
    report["blocked"] |= any(not p["exact"] for p in pairs)
    return report


def pages(run=False):
    original,seen,fresh = split()
    previous = json.loads((ROOT/"physical-checkpoint.json").read_bytes())["pages"]
    if len(previous) != 2:
        raise ValueError("Missing original comparators")
    for i,paper in enumerate(original+seen+fresh):
        new = paper in fresh
        directory = PAIRS/".build/930" if new else FRESH
        path,baseline = source(paper,paper not in original,previous[i] if i<2 else None,directory)
        for mode in (("real","pixel") if new else ("real","fade")):
            png = path
            if mode == "pixel":
                gray = np.asarray(Image.open(path).convert("L"))
                png = derived(PAIRS/("pixel-"+path.name),pixelate(gray),run)
            if new:
                data = restored(png,None,False,run,PAIRS)
            else:
                data = restored(png,baseline,mode=="fade",False)
            size,_,before,raster,attempts = data
            record = PAIRS/(mode+"-"+path.stem+"-evidence.json")
            cells = candidate(raster,before,attempts,record,run)
            yield paper,mode,new,raster,size,before,cells


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--stage",action="store_true")
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    PAIRS.mkdir(exist_ok=True)
    if args.stage:
        for paper in split()[2]:
            stage(paper,PAIRS)
        return
    reports = []
    for paper,mode,new,raster,size,before,cells in pages(args.run):
        result = score(paper,size,before,cells)
        result.update(source=paper["sha256"],mode=mode,fresh=new)
        reports.append(result)
        pairs = result["pairs"]
        print(raster.stem,mode,"regions",result["regions"],"/",result["values"],
              "exact",result["previous"]["correct"],"->",result["counts"],
              "pairs",sum(p["placed"] for p in pairs),sum(p["exact"] for p in pairs),len(pairs),
              "offsets",len(result["offsets"]),"lost",result["lost"],
              "unverifiable",result["unverifiable"],flush=True)
    blocked = any(r["blocked"] for r in reports)
    (PAIRS/"checkpoint.json").write_text(json.dumps(
        dict(pages=reports,review_only=True,blocked=blocked),indent=2,allow_nan=False)+"\n")
    if args.check and blocked:
        raise SystemExit("Incomplete paired or decimal evidence")


if __name__ == "__main__":
    main()
