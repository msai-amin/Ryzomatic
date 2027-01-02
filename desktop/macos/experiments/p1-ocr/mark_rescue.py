"""Supplement missing marks only. Resolve shape before examining OCR votes."""

from collections import Counter
from itertools import combinations
import json
import re

import cv2
import numpy as np

from mark_confirmation import holdout
from mark_final import final_papers
from mark_recheck import parse
from mark_spectra import SPECTRA
from physical_marks import OUT, labels, render, tiles
from tail_witness import component, optical_mark
from third_reader import recognizer


def stable(views):
    active = [v for v in views if v]
    # Ignore isolated fragments, but reject two persistent locations.
    groups = [[v for v in active if v[1]<=x<v[2]] for x in {v[1] for v in active}]
    peaks = [g for g in groups if len(g)>=4]
    if not peaks:
        return
    if max(min(v[1] for v in g) for g in peaks)>=min(max(v[2] for v in g) for g in peaks):
        return
    group = max(peaks,key=len)
    mark,n = Counter(v[0] for v in group).most_common(1)[0]
    if n>=4 and n>=2*len(group)/3:
        return mark


def resolve(tile,reads,infer):
    mark = stable([component(tile,k) for k in range(90,231,10)])
    if not mark or any(re.search(r"[+%\u2212-]",r["text"]) for r in reads):
        return "unknown",[]
    # Do not treat alternative crops of a single scan as independent
    # acquisitions. Require an original read supporting the same literal.
    x,y,w,h = cv2.boundingRect((tile<145).astype("uint8"))
    body = tile[y:y+h,x:x+w]
    if mark=="point":
        extra = [infer(np.pad(body,round(h*k),constant_values=255)) for k in (.1,.2)]
    else:
        extra = [infer(np.rint(255*(body/255)**k).astype("uint8")) for k in (1.5,2)]
    originals = [parse(r) for r in reads]
    for pair in combinations(reads+extra,2):
        if optical_mark(pair)==mark and parse(pair[0]) in originals:
            digits = re.sub("[,.]","",parse(pair[0]))
            if all(not v or re.sub("[,.]","",v)==digits for v in originals):
                return mark,extra
    return "unknown",extra


def review(paper,first,last,infer):
    gray,raster = render(paper,False)
    if any(r["source"]!=paper["sha256"] or r["raster"]!=raster for r in (first,last)):
        raise ValueError("Changed source")
    items = []
    for (box,tile),a,b in zip(tiles(gray,paper["regions"]),first["records"],
                              last["records"],strict=True):
        if box!=a["box"] or box!=b["box"]:
            raise ValueError("Changed geometry")
        prior = b["value"]
        value,extra = resolve(tile,a["reads"],infer) if prior=="unknown" else (prior,[])
        items.append(dict(box=box,prior=prior,value=value,extra=extra))
    counts = Counter()
    for item,label in zip(items,labels(paper["regions"]),strict=True):
        counts[label+"_"+item["value"]] += 1
    return dict(source=paper["sha256"],records=items,counts=counts)


def development():
    def load(name):
        return json.loads((OUT/(name+".json")).read_bytes())
    prior = load("conflicts")["development"]
    yield from zip(holdout(),load("confirmation")["reports"],prior["confirmation"],strict=True)
    yield SPECTRA,load("spectra")["before"],prior["spectra"][0]
    for p,r in zip(final_papers(),load("final")["reports"],strict=True):
        yield p,r["initial"],r["final"]


if __name__=="__main__":
    infer = recognizer()
    results = [review(*args,infer) for args in development()]
    total = sum((r["counts"] for r in results),Counter())
    print(total)
    (OUT/"rescue.json").write_text(json.dumps(dict(
        review_only=True,development=results),allow_nan=False,indent=2)+"\n")
    if total!=Counter(tail_tail=123,point_point=180,integer_unknown=126):
        raise SystemExit("Unresolved punctuation")
