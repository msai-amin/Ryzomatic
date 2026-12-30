"""Audit the complete final spectral block on the original grayscale samples."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import subprocess

import cv2
import numpy as np

from dense_confirmation import PAPERS
from paired_gate import digest
from physical_marks import OUT, labels
from source_reread import capture, line_text, optical
from third_reader import recognizer
from whole_marks import decide


def images(full=False):
    p = PAPERS[0]
    path = OUT/Path(p["source"]).name
    if digest(path)!=p["sha256"]:
        raise ValueError("Changed primary PDF")
    # The pinned page contains a single page-sized 600 dpi JPEG (object 14).
    stream = subprocess.check_output(["qpdf","--show-object=14","--raw-stream-data",path])
    raw = cv2.imdecode(np.frombuffer(stream,np.uint8),cv2.IMREAD_GRAYSCALE)
    if raw.shape!=(6064,4498):
        raise ValueError("Unexpected page dimension")
    old = json.loads((OUT/"dense-confirmation.json").read_bytes())["reports"][0]["initial"]
    if old["source"]!=p["sha256"]:
        raise ValueError("Wrong source")
    rows = sum(group["rows"] for group in p["regions"]) if full else p["regions"][-1]["rows"]
    for i,r in enumerate(old["records"][-2*rows:]):
        x,y,z,b = [round(k*len(raw)/6900) for k in r["box"]]
        image = raw[y:b,x:z]
        if not image.size:
            raise ValueError("Empty crop")
        yield dict(index=i,box=[x,y,z,b],sha=hashlib.sha256(image.tobytes()).hexdigest()),image


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    run = cli.parse_args().run
    items = list(images())
    path = OUT/"jpeg-marks.json"
    if run:
        reader = recognizer()
        records = capture(items)
        for r,(_,tile) in zip(records,items,strict=True):
            x,y,w,h = cv2.boundingRect((tile<145).astype("uint8"))
            r["reads"] = [reader(tile),reader(tile[y:y+h,x:x+w])]
        path.write_text(json.dumps(dict(review_only=True,records=records),allow_nan=False)+"\n")
    records = json.loads(path.read_bytes())["records"]
    decisions = []
    for (meta,_),r in zip(items,records,strict=True):
        if any(r[k]!=v for k,v in meta.items()) or any(len(r[k])!=2 for k in ("words","vision")):
            raise ValueError("Changed JPEG evidence")
        votes = [line_text(v) for v in r["vision"]]+[optical(v) for v in r["words"]]
        decisions.append(decide(votes,r["reads"]))
    counts = Counter(l+"_"+v for l,v in zip(labels(PAPERS[0]["regions"][-1:]),decisions,strict=True))
    print(counts,"disputed",decisions[-11],decisions[-1])
    if counts!=Counter(point_point=16,tail_tail=16):
        raise SystemExit("Incomplete JPEG confirmation")


if __name__=="__main__":
    main()
