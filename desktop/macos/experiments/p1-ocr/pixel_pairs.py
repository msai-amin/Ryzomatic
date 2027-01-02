"""Isolated primary image pass. No registration, embedded strings or drafts."""

import argparse
from collections import Counter
from io import BytesIO
import json

import cv2
import numpy as np
from PIL import Image

from coarse_gate import coarse_trials
from paired_gate import score
from paired_refine import challenge
from primary_pairs import match
from primary_register import OUT, SHA, extract, layout
from source_reread import capture, reread


def dot(tile):
    # Require a separate baseline component between two full-height groups.
    ink = (tile==0).astype("uint8")
    stats = cv2.connectedComponentsWithStats(ink)[2][1:]
    marks = [(x,w) for x,y,w,h,_ in stats if w<=2 and h<=2
             and y+h>=len(tile)-1 and y>=len(tile)//2
             and 14<=x<=22 and ink[:,:x].any(1).sum()>=5
             and ink[:,x+w:].any(1).sum()>=5]
    return "point" if len(marks)==1 else "unknown"


def distance_view(tile):
    # Interpolate signed distances between ink and paper instead of
    # interpolating brightness. Preserve every native sample's sign.
    ink = np.pad((tile==0).astype("uint8"),1)
    distance = cv2.distanceTransform(ink,cv2.DIST_L2,5)-cv2.distanceTransform(
        1-ink,cv2.DIST_L2,5)
    field = cv2.resize(distance,None,fx=8,fy=8,interpolation=cv2.INTER_CUBIC)
    return np.clip(128-175*field,0,255).astype("uint8")


def read(run,distance=False):
    page = np.asarray(Image.open(BytesIO(extract("pgmraw","-r96"))))
    slots = list(layout(page))
    items = []
    for meta,tile in slots:
        if meta["kind"]=="body":
            if distance:
                items.append((dict(meta,mark=dot(tile)),distance_view(tile)))
                continue
            # Preserve spacing and punctuation. Interpolate the entire
            # line, then compensate for heavy ink uniformly.
            enlarged = cv2.resize(tile,None,fx=10,fy=9,interpolation=cv2.INTER_LINEAR)
            view = cv2.dilate(enlarged,np.ones((2,2),np.uint8))
            items.append((dict(meta,mark=dot(tile)),np.pad(view,6,constant_values=255)))
    path = OUT/("pixel-distance.json" if distance else "pixel-only.json")
    if run:
        path.write_text(json.dumps(dict(source=SHA,reads=capture(items)),allow_nan=False)+"\n")
    data = json.loads(path.read_bytes())
    if data["source"]!=SHA or len(items)!=46 or len(slots)!=66:
        raise ValueError("Incomplete primary grid")
    for (meta,_),record in zip(items,data["reads"],strict=True):
        if any(record[k]!=v for k,v in meta.items()):
            raise ValueError("Displaced image evidence")
    return data["reads"]


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--distance",action="store_true")
    args = cli.parse_args()
    reads = read(args.run,args.distance)
    paper,_,png,size,_,before = next(t for t in coarse_trials()
                                      if t[0]["sha256"]==SHA and t[1]=="real")
    cells = reread(paper,png,before,False)
    remaining = {tuple(c["box"]):c for c in cells}
    evidence = {}
    for r in reads:
        c = remaining.pop(match(r,remaining))
        ev = challenge(c,r)
        evidence[r["row"],r["column"]] = ev
        if not c["supported"] and ev["approved"]:
            c.update(literal=ev["approved"],supported=True)
    if remaining or len(evidence)!=46:
        raise ValueError("Incomplete image correspondence")
    result = score(paper,size,before,cells)
    stats = Counter()
    for s in result["slots"]:
        ev = evidence.get((s["row"],s["column"]))
        if (ev is None)!=(s["result"]=="blank"):
            raise ValueError("Leader mismatch")
        if ev:
            for method in ("vision","words"):
                stats[method] += s["expected"] in ev[method]
            stats["point"] += ev["mark"]=="point"
            stats["approved"] += bool(ev["approved"])
    pairs = result["pairs"]
    print(stats,result["counts"],"placed",sum(p["placed"] for p in pairs),
          "verified",sum(p["exact"] for p in pairs))
    if len(pairs)!=11 or result["lost"] or not all(p["exact"] for p in pairs):
        raise SystemExit("Unverified primary pairs")


if __name__=="__main__":
    main()
