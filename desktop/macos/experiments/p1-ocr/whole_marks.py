"""Independent intact-line witnesses for withheld physical punctuation."""

import argparse
from collections import Counter
import hashlib
import json
import re

import cv2

from dense_confirmation import PAPERS
from mark_rescue import development
from mark_recheck import parse
from physical_marks import OUT, labels, render, tiles
from source_reread import capture, line_text, optical


def sheets():
    previous = json.loads((OUT/"rescue.json").read_bytes())["development"]
    for (p,a,_),b in zip(development(),previous,strict=True):
        yield p,a,b
    dense = json.loads((OUT/"dense-confirmation.json").read_bytes())
    for p,r in zip(PAPERS,dense["reports"],strict=True):
        yield p,r["initial"],r["final"]


def candidates(p,a,b):
    gray,raster = render(p,False)
    if raster!=a["raster"] or any(p["sha256"]!=r["source"] for r in (a,b)):
        raise ValueError("Changed document")
    for i,((box,tile),s,t) in enumerate(zip(tiles(gray,p["regions"]),a["records"],
                                            b["records"],strict=True)):
        if s["box"]!=box or t["box"]!=box:
            raise ValueError("Displaced mark")
        if t["value"]=="unknown":
            view = cv2.resize(tile,None,fx=60/len(tile),fy=60/len(tile),interpolation=cv2.INTER_AREA)
            yield dict(source=p["sha256"],index=i,box=box,
                       digest=hashlib.sha256(view.tobytes()).hexdigest()),view


def decide(texts,reads):
    if len(texts)!=4 or len(reads)!=2:
        raise ValueError("Incomplete intact-line evidence")
    if not all(re.fullmatch(r"[0-9]+[.,] *[0-9]+",v or "") for v in texts):
        return "unknown"
    values = {v.replace(" ","") for v in texts}
    if len(values)!=1:
        return "unknown"
    value = values.pop()
    old = [parse(r) for r in reads]
    if value not in old or any(not v or re.split("[.,]",v)!=re.split("[.,]",value) for v in old):
        return "unknown"
    return "tail" if "," in value else "point"


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    run = cli.parse_args().run
    pages = list(sheets())
    items = [v for page in pages for v in candidates(*page)]
    path = OUT/"whole-marks.json"
    if run:
        path.write_text(json.dumps(dict(review_only=True,records=capture(items)),allow_nan=False)+"\n")
    records = json.loads(path.read_bytes())["records"]
    results = {}
    for (meta,_),record in zip(items,records,strict=True):
        if any(record[k]!=v for k,v in meta.items()) or any(
                len(record[k])!=2 for k in ("vision","words")):
            raise ValueError("Changed intact observations")
        texts = [line_text(v) for v in record["vision"]]+[optical(v) for v in record["words"]]
        results[meta["source"],meta["index"]] = texts
    total = Counter()
    for p,a,b in pages:
        counts = Counter()
        for i,(s,t,label) in enumerate(zip(a["records"],b["records"],labels(p["regions"]),strict=True)):
            if t["value"]=="unknown":
                value = decide(results.pop((p["sha256"],i)),s["reads"])
                counts[label+"_"+value] += 1
        print(p["page"],counts)
        total += counts
    print("Total",total)
    if results or total!=Counter(tail_tail=5,point_point=2,integer_unknown=127):
        raise SystemExit("Incomplete independent readings")


if __name__=="__main__":
    main()
