"""Audit weak single-scale points and uncertain but consistent marks."""

from collections import Counter
from itertools import combinations
import json
import re

import cv2
import numpy as np

from mark_confirmation import holdout
from physical_marks import MANIFEST, OUT, inspect, labels, render, tiles
from tail_witness import FRESH, component, optical_mark
from third_reader import recognizer, validate_read


def parse(read):
    validate_read(read)
    if re.fullmatch(r"[0-9]+[,.] *[0-9]+",read["text"]):
        return read["text"].replace(" ","")


def conflict(reads):
    a,b = map(parse,reads)
    return bool(a and b and a!=b and a.replace(",",".")==b.replace(",","."))


def recheck(tile,prior,reads,infer):
    if prior!="unknown":
        if conflict(reads):
            base = inspect(tile)
            if base["compact"]!=prior or base["physical"]!=prior:
                return "unknown",None
        return prior,None
    a,b = map(parse,reads)
    if not a or a!=b:
        return prior,None
    # Only retry if all contrast cuts agree on one physical component.
    mark = "tail" if "," in a else "point"
    cuts = [component(tile,k) for k in (110,145,170)]
    if (any(not v or v[0]!=mark for v in cuts)
            or max(v[1] for v in cuts)>=min(v[2] for v in cuts)):
        return prior,None
    x,y,w,h = cv2.boundingRect((tile<145).astype("uint8"))
    padded = np.pad(tile[y:y+h,x:x+w],max(1,round(h*.1)),constant_values=255)
    extra = infer(padded)
    if parse(extra)==a and any(optical_mark(pair)==mark for pair in combinations([*reads,extra],2)):
        return mark,extra
    return prior,extra


def audit(paper,report,infer):
    gray,raster = render(paper,False)
    if raster!=report["raster"] or paper["sha256"]!=report["source"]:
        raise ValueError("Different page")
    records = []
    for item,(box,tile) in zip(report["records"],tiles(gray,paper["regions"]),strict=True):
        if item["box"]!=box:
            raise ValueError("Moved punctuation crop")
        prior = item["followup"]
        value,extra = recheck(tile,prior,item["reads"],infer)
        records.append(dict(box=box,prior=prior,value=value,extra=extra))
    counts = Counter()
    for r,label in zip(records,labels(paper["regions"]),strict=True):
        counts[label+"_"+r["value"]] += 1
        if r["prior"]==label and r["value"]!=label:
            raise ValueError("Lost previously correct mark")
    return dict(source=paper["sha256"],raster=raster,counts=counts,records=records)


def main():
    groups = [("corroborated",json.loads(MANIFEST.read_bytes())),
              ("fresh-tail",[FRESH]),("confirmation",holdout())]
    infer = recognizer()
    results = {}
    for name,papers in groups:
        previous = json.loads((OUT/(name+".json")).read_bytes())
        reports = [audit(p,r,infer) for p,r in zip(papers,previous["reports"],strict=True)]
        results[name] = reports
        print(name,sum((r["counts"] for r in reports),Counter()))
    (OUT/"mark-recheck.json").write_text(json.dumps(dict(
        review_only=True,development=results),allow_nan=False,indent=2)+"\n")
    total = sum((r["counts"] for group in results.values() for r in group),Counter())
    if total!=Counter(point_point=249,tail_tail=339,integer_unknown=42):
        raise SystemExit("Incomplete physical mark recovery")


if __name__=="__main__":
    main()
