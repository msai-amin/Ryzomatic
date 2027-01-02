"""Frozen follow-up on new physical papers. No adjustment after scoring."""

import argparse
from collections import Counter
import json
from pathlib import Path

import cv2

from paired_gate import digest, split
from physical_marks import MANIFEST, SHA, OUT, labels, render
from tail_witness import FRESH, evaluate
from third_reader import SHA as MODEL, recognizer


DATA = Path(__file__).with_name("mark-confirmation.json")
PINS = {
    DATA.name: "f9aaa39539aea45a93164d05341846e604c2d9917411cbc44336452caadeb50a",
    "tail_witness.py": "62f4074ccfe70d4c517dc18840ff3d68fde551fe4eb80e13aec72197e3794a9f",
    "third_reader.py": "2b562fd6e4ed7d3c37902862c67f7690e9b9a5b29389c708f239af5083d83bfc",
    "physical_marks.py": "e3b5315d34c542008601a0a350f485093e1588021f95da727734f81a14215b24",
}


def holdout():
    if digest(MANIFEST)!=SHA or any(digest(DATA.with_name(k))!=v for k,v in PINS.items()):
        raise ValueError("New trial required: changed frozen inputs or detector")
    known = [p for group in split() for p in group]+json.loads(MANIFEST.read_bytes())+[FRESH]
    seen = {p.get(k) for p in known for k in ("sha256","reference_sha256")}
    papers = json.loads(DATA.read_bytes())
    for p in papers:
        if p["sha256"] in seen:
            raise ValueError("Overlapping physical scan")
        seen.add(p["sha256"])
    return papers


def tally(report,regions):
    counts = Counter()
    for record,label in zip(report["records"],labels(regions),strict=True):
        value = record["followup"]
        if record["answer"]!="unknown" and value!=record["answer"]:
            raise ValueError("Changed earlier classification")
        counts[label+"_"+value] += 1
    return counts


def whole_views(infer):
    def read(source,raster,box,tile):
        x,y,w,h = cv2.boundingRect((tile<145).astype("uint8"))
        if not h:
            raise ValueError("Empty crop")
        return [infer(tile),infer(tile[y:y+h,x:x+w])]
    return read


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    run = cli.parse_args().run
    papers = holdout()
    read = whole_views(recognizer())
    reports = []
    total = Counter()
    for paper in papers:
        if run:
            render(paper,True)
        report = evaluate(paper,read)
        counts = tally(report,paper["regions"])
        print(paper["page"],"before dense",report["counts"],"frozen",counts,flush=True)
        reports.append(report)
        total += counts
    path = OUT/"confirmation.json"
    result = dict(review_only=True,pins=PINS,model=MODEL,counts=total,reports=reports)
    if run and not path.exists():
        path.write_text(json.dumps(result,allow_nan=False,indent=2)+"\n")
    if json.loads(path.read_bytes())!=result:
        raise ValueError("Changed holdout replay")
    print("Frozen total",total)
    if total!=Counter(tail_tail=43,point_point=38,integer_unknown=30):
        raise SystemExit("Incomplete or unsafe independent punctuation")


if __name__=="__main__":
    main()
