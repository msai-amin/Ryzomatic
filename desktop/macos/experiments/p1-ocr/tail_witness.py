"""Supplemental evidence for missing marks. Never turn a comma into a point."""

import argparse
from collections import Counter
import json
import re

import cv2

from paired_gate import digest
from physical_marks import MANIFEST, SHA, OUT, inspect, labels, mark_at, render, tiles
from third_reader import collect, recognizer


FRESH = dict(source="https://nvlpubs.nist.gov/nistpubs/jres/9/jresv9n4p509_A2b.pdf",
             sha256="88098c6a5322c1d41e7dbe0283d556b30b16cfb526dfba78783dcc7a201d8f86",
             page=8,clockwise=True,regions=[
                 dict(y=[290,611],columns=[[447,489],[499,540],[551,592],
                                           [672,715],[724,767],[777,820],
                                           [898,931],[939,966],[974,1002]],
                      rows=24,marks=[","]*6+["."]*3)])


def optical_mark(reads):
    if len(reads)!=2:
        raise ValueError("Missing whole-cell views")
    # Only score the separator. Both intact strings must agree on every
    # digit too, but that does not certify those digits for indexing.
    literals = set()
    for r in reads:
        text = r["text"]
        match = re.fullmatch(r"[0-9]+([,.]) *[0-9]+",text)
        if not match or len(r["scores"])!=len(text):
            return
        if not .95<=r["scores"][match.start(1)]<=1:
            return
        literals.add(text.replace(" ",""))
    if len(literals)==1:
        return "tail" if "," in literals.pop() else "point"


def corroborated(tile,reads):
    if optical_mark(reads)!="tail":
        return False
    # A weak tail can disappear at the darkest cut. It must be visible
    # at both lighter cuts and extend the same mark, not a second one.
    dark,mid,light = [mark_at(tile,k) for k in (110,145,170)]
    if not mid or not light or mid[0]!="tail" or light[0]!="tail":
        return False
    seen = [v for v in (dark,mid,light) if v]
    return max(v[1] for v in seen)<min(v[2] for v in seen)


def measure(tile,reads):
    state = inspect(tile)["combined"]
    answer = "tail" if state=="unknown" and corroborated(tile,reads) else state
    return dict(previous=state,answer=answer)


def component(tile,level):
    # Dense rows can include fragments of the previous line. Estimate
    # the baseline from full-height components, not the crop boundary.
    stats = cv2.connectedComponentsWithStats((tile<level).astype("uint8"))[2][1:].tolist()
    h = max((v[3] for v in stats),default=0)
    body = [v for v in stats if v[3]>.64*h]
    if h<12 or len(body)<2:
        return
    top = min(v[1] for v in body)
    base = max(v[1]+v[3] for v in body)
    marks = []
    for x,y,w,d,area in stats:
        if not (.05*h<=w<=.4*h and .05*h<=d<=.55*h and y>=top+.48*h and area>=.25*w*d):
            continue
        if not any(v[0]+v[2]<=x+1 for v in body) or not any(v[0]>=x+w-1 for v in body):
            continue
        depth = (y+d-base)/h
        compact = y+d/2<=base and .8<=d/w<=1.25 and area>=.5*w*d
        if depth>.05 and d>=1.25*w:
            marks.append(("tail",x,x+w))
        elif depth>=-.1 and (compact or (depth<=.04 and .7<=d/w<=1.45)):
            marks.append(("point",x,x+w))
    if len(marks)==1:
        return marks[0]


def dense(tile,reads):
    mark = optical_mark(reads)
    views = [v for level in (110,145,170) if (v:=component(tile,level))]
    if (mark and len(views)>=2 and all(v[0]==mark for v in views)
            and max(v[1] for v in views)<min(v[2] for v in views)):
        return mark
    return "unknown"


def evaluate(paper,reader):
    gray,raster = render(paper,False)
    records = []
    for box,tile in tiles(gray,paper["regions"]):
        reads = reader(paper["sha256"],raster,box,tile)
        result = measure(tile,reads)
        followup = result["answer"]
        if followup=="unknown":
            followup = dense(tile,reads)
        records.append(dict(box=box,reads=reads,followup=followup,**result))
    counts = Counter()
    development = Counter()
    for entry,label in zip(records,labels(paper["regions"]),strict=True):
        counts[label+"_"+entry["answer"]] += 1
        development[label+"_"+entry["followup"]] += 1
        if entry["previous"]==label and entry["answer"]!=label:
            raise ValueError("Lost incumbent")
        if entry["previous"]!=entry["answer"]:
            counts["changed"] += 1
    return dict(source=paper["sha256"],raster=raster,records=records,counts=counts,
                development=development)


def replay():
    if digest(MANIFEST)!=SHA:
        raise ValueError("Changed document list")
    previous = json.loads((OUT/"checkpoint.json").read_bytes())
    if previous["manifest"]!=SHA:
        raise ValueError("Changed reference manifest")
    observations = iter(collect("physical"))

    def read(source,raster,box,tile):
        r = next(observations)
        if any(r["inputs"][k]!=v for k,v in dict(source=source,raster=raster,box=box).items()):
            raise ValueError("Displaced whole-cell evidence")
        return r["reads"]

    results = []
    for paper,prior in zip(json.loads(MANIFEST.read_bytes()),previous["reports"],strict=True):
        report = evaluate(paper,read)
        if any(report[k]!=prior[k] for k in ("source","raster")):
            raise ValueError("Changed scan")
        for before,after in zip(prior["records"],report["records"],strict=True):
            if before["box"]!=after["box"] or before["combined"]!=after["previous"]:
                raise ValueError("Changed original decision")
        results.append(report)
    if next(observations,None) is not None:
        raise ValueError("Unused records")
    return results


def fresh(run):
    if digest(MANIFEST)!=SHA or FRESH["sha256"] in {
            p["sha256"] for p in json.loads(MANIFEST.read_bytes())}:
        raise ValueError("Non-independent scan")
    if run:
        render(FRESH,True)
    reader = recognizer()

    def read(source,raster,box,tile):
        x,y,w,h = cv2.boundingRect((tile<145).astype("uint8"))
        return [reader(tile),reader(tile[y:y+h,x:x+w])]

    return [evaluate(FRESH,read)]


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--fresh",action="store_true")
    cli.add_argument("--run",action="store_true")
    args = cli.parse_args()
    results = fresh(args.run) if args.fresh else replay()
    counts = sum((v["counts"] for v in results),Counter())
    path = OUT/("fresh-tail.json" if args.fresh else "corroborated.json")
    path.write_text(json.dumps(dict(
        review_only=True,counts=counts,reports=results),indent=2,allow_nan=False)+"\n")
    development = sum((v["development"] for v in results),Counter())
    print("Frozen",counts,"development",development)
    target = (Counter(point_point=72,tail_tail=144) if args.fresh else
              Counter(point_point=139,tail_tail=152,integer_unknown=12))
    changed = counts.pop("changed",0)
    if counts!=target or development!=target or (not args.fresh and changed!=5):
        raise SystemExit("Incomplete corroboration")


if __name__=="__main__":
    main()
