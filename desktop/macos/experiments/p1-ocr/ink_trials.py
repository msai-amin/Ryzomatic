"""Measure the verification ceiling and retry intact numbers with new ink views."""

import argparse
from collections import Counter
from io import BytesIO
import hashlib
import json

import cv2
import numpy as np
from PIL import Image

from coarse_gate import coarse_trials
from figure_evidence import incompatible
from paired_gate import score
from paired_refine import challenge
from pixel_pairs import dot, match
from primary_register import SHA, OUT, layout, extract
from source_reread import capture, line_text, optical, reread, number


def views(tile):
    # Vary the horizontal stroke compensation without splitting, inserting
    # or re-spacing any glyph. The third profile is reserved for confirmation.
    large = cv2.resize(np.pad(tile,1,constant_values=255),None,fx=10,fy=10,
                       interpolation=cv2.INTER_LANCZOS4)
    for width in (3,5,4):
        thinned = cv2.dilate(large,np.ones((1,width),np.uint8))
        yield cv2.GaussianBlur(thinned,(7,7),1.4)


def eligible(c):
    value = c.get("figure_agreement")
    old = c.get("whole_readings",[])
    return bool(value and c.get("probe")==value and len(old)==8
                and not any(incompatible(v,value) for v in old)
                and all(sum(number(v)==value for v in side)>=2 for side in (old[:4],old[4:])))


def observations(run):
    gray = np.asarray(Image.open(BytesIO(extract("pgmraw","-r96"))))
    items = []
    for meta,tile in layout(gray):
        if meta["kind"]!="body":
            continue
        for i,image in enumerate(views(tile)):
            items.append((dict(meta,profile=i,mark=dot(tile),
                               sha=hashlib.sha256(image.tobytes()).hexdigest()),image))
    path = OUT/"ink-trials.json"
    if run:
        path.write_text(json.dumps(dict(source=SHA,review_only=True,records=capture(items)),
                                   allow_nan=False)+"\n")
    data = json.loads(path.read_bytes())
    if data["source"]!=SHA or len(items)!=138:
        raise ValueError("Unexpected primary grid")
    for (meta,_),v in zip(items,data["records"],strict=True):
        if any(v[k]!=value for k,value in meta.items()) or len(v["vision"])!=2 or len(v["words"])!=2:
            raise ValueError("Missing or displaced evidence")
    return data["records"]


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    records = observations(cli.parse_args().run)
    paper,_,png,size,_,before = next(t for t in coarse_trials()
                                      if t[0]["sha256"]==SHA and t[1]=="real")
    cells = reread(paper,png,before,False)
    remaining = {tuple(c["box"]):c for c in cells}
    trials = {}
    stats = Counter()
    for i in range(0,len(records),3):
        first,second,last = records[i:i+3]
        cell = remaining.pop(match(last,remaining))
        batch = [first,second]
        fresh = [line_text(v) for r in batch for v in r["vision"]]
        fresh += [optical(v) for r in batch for v in r["words"]]
        candidate = dict(cell,whole_readings=fresh)
        if not cell["supported"]:
            stats["original_eligible"] += eligible(cell)
            stats["fresh_eligible"] += eligible(candidate)
            stats["trial_approved"] += bool(challenge(candidate,last)["approved"])
        # Trial evidence must never overwrite or waive original conflicts.
        trials[last["row"],last["column"]] = fresh
    if remaining or len(trials)!=46:
        raise ValueError("Incomplete primary audit")
    result = score(paper,size,before,cells)
    for s in result["slots"]:
        if s["result"]!="blank":
            votes = trials[s["row"],s["column"]]
            for key,side in (("vision",votes[:4]),("words",votes[4:])):
                stats[key] += any(number(v)==s["expected"] for v in side)
    print(stats,result["counts"],sum(p["exact"] for p in result["pairs"]),"verified pairs")
    if result["lost"] or len(result["pairs"])!=11 or not all(p["exact"] for p in result["pairs"]):
        raise SystemExit("Incomplete optical evidence")


if __name__=="__main__":
    main()
