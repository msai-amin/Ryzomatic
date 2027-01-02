"""Fixed paired Tesseract probes on SIM frames. Development evidence only."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from functools import partial
import hashlib
import json
import os
import re
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from film_restore import MODEL, OUT, compare, load, restore
from microfilm import crops, decide, observations, optical
from neighbor_bands import single_line
from paired_gate import digest

FAST = "7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2"
# Per reader: two mandatory renders, then two veto-only renders.
PROBES = {
    MODEL: [(8,1.9,1.5,-.05),(8,2.2,1.5,-.05),(12,1.9,1.5,-.05),(12,2.2,1.5,-.05)],
    FAST: [(24,2.3,1.5,.13),(24,2.3,1.5,.15),(24,2.4,1.6,.17),(26,2.3,1.5,.13)],
}


def render(tile,steps,x,y,shear):
    a = restore(tile,steps)
    matrix = np.array([[1.,shear,0.],[0.,1.,0.]])
    a = cv2.warpAffine(a,matrix,(156,28),borderValue=255,flags=cv2.INTER_CUBIC)
    return cv2.resize(np.pad(a,4,constant_values=255),None,fx=x,fy=y,interpolation=cv2.INTER_CUBIC)


def capture(key,tiles):
    path = OUT if key==MODEL else Path("/opt/homebrew/share/tessdata")
    if digest(path/"eng.traineddata")!=key:
        raise ValueError("Unexpected English weights")
    previous = os.environ.get("TESSDATA_PREFIX")
    try:
        os.environ["TESSDATA_PREFIX"] = str(path.resolve())
        with ThreadPoolExecutor(max_workers=5) as pool:
            return list(pool.map(partial(single_line,border=0),map(Image.fromarray,tiles)))
    finally:
        if previous is None:
            os.environ.pop("TESSDATA_PREFIX",None)
        else:
            os.environ["TESSDATA_PREFIX"] = previous


def evidence(run):
    items = list(crops())
    groups = []
    for key,settings in PROBES.items():
        path = OUT/("paired-film-tight-"+key[:12]+".json")
        tiles = [render(t,*cfg) for _,t in items for cfg in settings]
        hashes = [hashlib.sha256(t.tobytes()).hexdigest() for t in tiles]
        if run:
            path.write_text(json.dumps(dict(weights=key,hashes=hashes,
                words=capture(key,tiles)),allow_nan=False))
        data = json.loads(path.read_bytes())
        if data["weights"]!=key or data["hashes"]!=hashes or len(data["words"])!=264:
            raise ValueError("Changed film views")
        words = [(optical(v) or "").replace(" ","") for v in data["words"]]
        groups.append([words[i:i+4] for i in range(0,len(words),4)])
    return list(zip(*groups,strict=True))


def verify(vision,groups):
    if len(vision)!=2 or len(groups)!=2 or any(len(g)!=4 for g in groups):
        raise ValueError("Incomplete fixed views")
    value = vision[0]
    if not re.fullmatch(r"[0-9]{4}\.[0-9]{3}",value) or vision[1]!=value:
        return None
    if any(t and t!=value for g in groups for t in g):
        return None
    # Neither a cross-model splice nor optional views can fill a gap.
    if any(g[:2]==[value,value] for g in groups):
        return value
    return None


def review(groups,vision,baseline):
    rows = []
    for old,g,v in zip(baseline,groups,vision,strict=True):
        prev = old["verified"]
        result = verify(v,g)
        if prev=="-":
            if any(re.search("[0-9]",t) for t in v+g[0]+g[1]):
                raise ValueError("New number on leader")
            result = "-"
        readings = v+g[0]+g[1]
        conflict = any(t and t!=old["prior"] for t in readings) if prev!="-" else False
        value = None if conflict else result or prev
        rows.append(dict(row=old["row"],column=old["column"],previous=prev,
                         historical_conflict=old["conflict"] or old["previous_conflict"],
                         vision=v,groups=g,conflict=conflict,fixed=result,combined=value))
    return rows


def score(rows):
    from paired_gate import split
    from primary_register import SHA
    paper, = [p for p in split()[1] if p["sha256"]==SHA]
    truth = [v for row in paper["reference"] for v in row.split()]
    if len(rows)!=66 or len(truth)!=66 or truth.count("-")!=20:
        raise ValueError("Changed table")
    for i,(r,t) in enumerate(zip(rows,truth,strict=True)):
        if (r["row"],r["column"])!=divmod(i,3) or r["previous"] not in (None,t):
            raise ValueError("Displaced baseline")
    for key in ("previous","fixed","combined"):
        bad = [i for i,r in enumerate(rows) if r[key]!=truth[i]]
        print(key,"matches",66-len(bad),"pairs",11-len({i//6 for i in bad}),"missing",bad)
    gained = [i for i,r in enumerate(rows) if not r["previous"] and r["combined"]==truth[i]]
    lost = [i for i in bad if rows[i]["previous"]]
    print("gained",gained,"lost",lost)
    (OUT/"paired-film-review.json").write_text(json.dumps(dict(
        review_only=True,probes=PROBES,rows=rows),indent=2,allow_nan=False))
    if lost or bad:
        raise SystemExit("Incomplete paired confirmation")


def vision_reads(run):
    from film_restore import views
    from scan_restore import batch, line_text
    tiles = [t for _,tile in crops() for t in list(views(tile))[:2]]
    hashes = [hashlib.sha256(t.tobytes()).hexdigest() for t in tiles]
    path = OUT/"paired-film-vision.json"
    if run:
        path.write_text(json.dumps(dict(hashes=hashes,records=list(batch(tiles))),allow_nan=False))
    data = json.loads(path.read_bytes())
    if data["hashes"]!=hashes or len(data["records"])!=132:
        raise ValueError("Changed Vision inputs")
    lines = [(line_text(t) or "").replace(" ","") for t in data["records"]]
    return [lines[i:i+2] for i in range(0,len(lines),2)]


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    run = cli.parse_args().run
    groups = evidence(run)
    vision = vision_reads(run)
    prior = compare(load(False),decide(observations(False)))
    score(review(groups,vision,prior))
