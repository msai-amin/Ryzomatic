"""Blind intact readings of native-grid cells. No text proposals or labels."""

import argparse
import json

import cv2
import numpy as np
from PIL import Image

from lattice_review import centers
from local_digits import localize
from paired_gate import PAIRS, digest, split
from source_reread import ROOT, OUT, capture, detail, registered


SCAN = "V48.N01.A01.pdf"
RECORD = OUT/"native-witness.json"


def prepare(gray):
    rows,cols = centers(gray),centers(gray.T)
    if not rows or not cols or abs(rows[0]-cols[0])>1:
        raise ValueError("Unstable native sampling grid")
    grid = gray[rows[1]][:,cols[1]]
    # Interpolate the complete rectangle in one pass. No glyph masks,
    # inserted separators or per-character spacing changes.
    image = cv2.resize(grid,None,fx=8,fy=8,interpolation=cv2.INTER_CUBIC)
    return np.pad(image,6,constant_values=255)


def crops(image,large,cells):
    sx,sy = large.width/image.width,large.height/image.height
    for c in cells:
        box = c.get("local_box",c["box"])
        rect = [round(x*scale) for x,scale in zip(box,(sx,sy,sx,sy),strict=True)]
        match = registered(image,large,box,np.asarray(image.crop(box)))
        meta = match[0] if match else dict(mark="unknown",correlation=None)
        yield dict(box=c["box"],local=box,rect=rect,**meta),prepare(np.asarray(large.crop(rect)))


def observations(run=False):
    paper, = [p for p in split()[1] if p["source"].endswith("/"+SCAN)]
    png = ROOT/"restoration"/("scan-"+SCAN+"-flat.png")
    fine = OUT/(png.stem+"-detail.png")
    record = PAIRS/("real-"+SCAN+"-evidence.json")
    source = json.loads(record.read_bytes())
    inputs = dict(source=paper["sha256"],raw=digest(png),fine=digest(fine),grid=digest(record))
    if inputs["raw"]!=source["raster"]:
        raise ValueError("Changed source raster")
    image = Image.open(png).convert("L")
    large = detail(paper,fine,False)
    cells = localize(image,source["paired"]["cells"])
    items = list(crops(image,large,cells))
    if run:
        RECORD.write_text(json.dumps(dict(inputs=inputs,records=capture(items)),
                                     allow_nan=False)+"\n")
    saved = json.loads(RECORD.read_bytes())
    if inputs!=saved["inputs"]:
        raise ValueError("Changed witness inputs")
    witnesses = {}
    for (expected,_),r in zip(items,saved["records"],strict=True):
        key = tuple(r["box"])
        if (key in witnesses or any(r[k]!=v for k,v in expected.items())
                or len(r["vision"])!=2 or len(r["words"])!=2):
            raise ValueError("Missing, duplicate or displaced witness")
        witnesses[key] = r
    return witnesses


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    print(len(observations(cli.parse_args().run)),"intact crops")
