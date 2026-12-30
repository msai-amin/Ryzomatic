"""Whole-table restoration trial. No references or earlier drafts at inference."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
import re

import cv2
import numpy as np
from PIL import Image

from microfilm import OUT, crops, line_text, optical, observations, decide
from neighbor_bands import single_line
from paired_gate import digest
from scan_restore import batch

MODEL = "8280aed0782fe27257a68ea10fe7ef324ca0f8d85bd2fd145d1c2b560bcb66ba"
SCALES = (2.2,2.35,1.8,2.0)



def restore(tile,steps):
    # Richardson-Lucy on optical darkness. Normalize against the paper,
    # not the brightest single pixel or a template numeral.
    ink = np.maximum(0,1-tile.astype(np.float32)/np.percentile(tile,95))
    estimate = ink.copy()
    def blur(a):
        return cv2.GaussianBlur(a,(9,9),1.45)
    for _ in range(steps):
        estimate *= blur(ink/np.maximum(blur(estimate),.0001))
    return (255*(1-np.clip(estimate,0,1))).astype(np.uint8)



def views(tile):
    base = np.pad(restore(tile,18),2,constant_values=255)
    for scale in SCALES:
        yield cv2.resize(base,None,fx=scale,fy=scale,interpolation=cv2.INTER_CUBIC)


def acquire(tiles):
    if digest(OUT/"eng.traineddata")!=MODEL:
        raise ValueError("Incorrect Tesseract model")
    vision = list(batch([v for group in tiles for v in group[:2]]))
    previous = os.environ.get("TESSDATA_PREFIX")
    try:
        os.environ["TESSDATA_PREFIX"] = str(OUT.resolve())
        with ThreadPoolExecutor(max_workers=4) as pool:
            words = list(pool.map(single_line,(Image.fromarray(v) for group in tiles for v in group)))
    finally:
        if previous is None:
            os.environ.pop("TESSDATA_PREFIX",None)
        else:
            os.environ["TESSDATA_PREFIX"] = previous
    if len(vision)!=2*len(tiles) or len(words)!=4*len(tiles):
        raise ValueError("Missing film views")
    return [dict(vision=vision[2*i:2*i+2],words=words[4*i:4*i+4]) for i in range(len(tiles))]


def load(run):
    path = OUT/"film-confirm.json"
    items = list(crops())
    tiles = [list(views(tile)) for _,tile in items]
    inputs = [dict(meta,views=[hashlib.sha256(v.tobytes()).hexdigest() for v in group])
              for (meta,_),group in zip(items,tiles,strict=True)]
    if run:
        path.write_text(json.dumps(dict(model=MODEL,inputs=inputs,records=acquire(tiles)),
                                   allow_nan=False))
    data = json.loads(path.read_bytes())
    if data["model"]!=MODEL or data["inputs"]!=inputs or len(data["records"])!=66:
        raise ValueError("Changed film inputs")
    return data["records"]


def confirm(v,w):
    if len(v)!=2 or len(w)!=4:
        raise ValueError("Missing whole views")
    accepted = [s for s in w if s]
    if (len(accepted)>=2 and re.fullmatch(r"[0-9]{4}\.[0-9]{3}",v[0])
            and all(s==v[0] for s in v+accepted)):
        return v[0]


def compare(records,prior):
    results = []
    for r,p in zip(records,prior,strict=True):
        v = [(line_text(t) or "").replace(" ","") for t in r["vision"]]
        w = [(optical(t) or "").replace(" ","") for t in r["words"]]
        candidate = confirm(v,w)
        old = p["value"]
        if old=="-":
            if any(re.search("[0-9]",s) for s in v+w):
                raise ValueError("New number on leader")
            candidate = "-"
        # Neither an old majority nor a better-looking scale can override
        # a confident conflict. The restored value must stand on its own.
        conflict = any(s and s!=old for s in v+w) if old!="-" else False
        supported = not conflict and ((candidate is not None and candidate==old) or p["intact"])
        fixed = supported and (p["intact"] or w[:2]==[old,old])
        # Diagnostic only: unchanged original Tesseract views can explain
        # a Vision-only dispute, but never count as restored reads.
        paired = (not conflict and old!="-" and v==[old,old] and
                  p["reads"][2:4]==[old,old] and old in w)
        results.append(dict(row=p["row"],column=p["column"],prior=old,
                            previous_intact=p["intact"],previous_conflict=p["conflict"],
                            restored=candidate,vision=v,words=w,conflict=conflict,
                            mixed=paired,retry=old if supported else None,
                            verified=old if fixed else None))
    return results


def score(results):
    from paired_gate import split
    from primary_register import SHA
    paper, = [p for p in split()[1] if p["sha256"]==SHA]
    truth = [v for row in paper["reference"] for v in row.split()]
    if len(results)!=66 or len(truth)!=66:
        raise ValueError("Incomplete film table")
    for i,(r,t) in enumerate(zip(results,truth,strict=True)):
        if (r["row"],r["column"])!=divmod(i,3) or r["prior"]!=t:
            raise ValueError("Baseline consensus or registration changed")
    lost = [i for i,r in enumerate(results) if r["previous_intact"] and not r["verified"]]
    disputed = [i for i,r in enumerate(results) if r["previous_conflict"]]
    print("original conflicts",disputed,"restored matches",
          [i for i in disputed if results[i]["restored"]==truth[i]],
          "mixed only",[i for i in disputed if results[i]["mixed"] and not results[i]["verified"]])
    for key in ("restored","retry","verified"):
        bad = [i for i,r in enumerate(results) if r[key]!=truth[i]]
        print(key,"numeric",46-len(bad),"pairs",[p+1 for p in range(11)
              if not any(i//6==p for i in bad)],"unresolved",bad,"lost",lost)
    (OUT/"film-review.json").write_text(json.dumps(dict(review_only=True,
        records=results),indent=2,allow_nan=False))
    if lost or bad:
        raise SystemExit("Incomplete film verification")


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    score(compare(load(cli.parse_args().run),decide(observations(False))))
