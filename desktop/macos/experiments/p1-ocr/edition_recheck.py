"""Adjudicate the archival print only. Never route a value into primary OCR."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import subprocess

import cv2
import numpy as np
from PIL import Image

from edition_audit import ARCHIVE, OUT, SHA, regions, separator, shape_readings, status
from native_cells import optical
from neighbor_bands import single_line
from paired_gate import digest
from scan_restore import batch, line_text


def reread(path,run):
    if digest(ARCHIVE)!=SHA:
        raise ValueError("Changed archive PDF")
    if run:
        subprocess.run(["pdftoppm","-f","25","-l","25","-singlefile","-scale-to","9600",
                        "-x","1460","-y","5200","-W","1960","-H","2600","-gray","-png",
                        str(ARCHIVE),str(path.with_suffix(""))],check=True)
    raw = OUT/"page.png"
    saved = json.loads((OUT/"observations.json").read_bytes())
    if saved["inputs"]!=dict(document=SHA,raster=digest(raw),reference_only=True):
        raise ValueError("Changed first reading")
    image = Image.open(path).convert("L")
    if image.size!=(1960,2600):
        raise ValueError("Changed reference crop")
    items = []
    for (box,g),r in zip(regions(np.asarray(Image.open(raw).convert("L"))),saved["records"],strict=True):
        if any(box[k]!=r[k] for k in box):
            raise ValueError("Displaced reference evidence")
        items.append((r,g))
    for (r,g),shape in zip(items,shape_readings(items),strict=True):
        if r["dash"]:
            continue
        if shape["optical"] and shape["optical"]!=shape["shape"]:
            raise ValueError("Original optical and shape evidence disagree")
        x,y,z,b = r["box"]
        rect = [2*(x-730),2*(y-2600),2*(z-730),2*(b-2600)]
        tile = np.asarray(image.crop(rect))
        yield dict(r,**shape,rect=rect),g,tile


def observe(items):
    # The same two unthresholded views for every number in the table.
    tiles = [cv2.resize(g,None,fx=f,fy=f,interpolation=cv2.INTER_CUBIC)
             for _,low,high in items for g,f in ((low,1.65),(high,.65))]
    vision = list(batch(tiles))
    if len(vision)!=len(tiles):
        raise ValueError("Missing Vision readings")
    with ThreadPoolExecutor(max_workers=4) as pool:
        words = list(pool.map(single_line,map(Image.fromarray,tiles)))
    return [dict(rect=r["rect"],vision=vision[2*i:2*i+2],words=words[2*i:2*i+2])
            for i,(r,_,_) in enumerate(items)]


def compact_point(tile):
    try:
        l,r = separator(tile)
    except ValueError:
        return False
    for cut in (150,185):
        ink = (tile<cut).astype(np.uint8)
        _,y,w,h = cv2.boundingRect(ink[:,l:r])
        if not w or not h or not .55<=w/h<=1.7 or y<.6*len(tile):
            return False
        ends = [np.flatnonzero(side.any(axis=1)) for side in (ink[:,:l],ink[:,r:])]
        if not all(len(v) for v in ends) or y+h > max(v[-1] for v in ends)+3:
            return False
    return True


def assess(r,tile,fresh):
    if (fresh["rect"]!=r["rect"] or len(fresh["words"])!=2 or len(fresh["vision"])!=2):
        raise ValueError("Mismatched optical views")
    whole = [line_text(o) for o in fresh["vision"]]
    words = [optical(o) for o in fresh["words"]]
    value = r["shape"]
    def clean(s):
        return s.replace(". ",".") if s else None
    ok = (value and status(r)!="unresolved" and compact_point(tile)
          and all(clean(v)==value for v in whole) and any(clean(v)==value for v in words))
    return dict(row=r["row"],column=r["column"],rect=r["rect"],shape=value,
                original=status(r),vision=whole,words=words,
                conflict=any(v and clean(v)!=value for v in words),corroborated=bool(ok))


def transcription(decisions,layout):
    # This is output only. Do not copy frozen labels into missing cells.
    numbers = iter(decisions)
    rows = []
    for i,(box,_) in enumerate(layout):
        if (box["row"],box["column"])!=divmod(i,3):
            raise ValueError("Missing or reordered reference position")
        if not i%3:
            rows.append([])
        if box["dash"]:
            rows[-1].append("-")
            continue
        value = next(numbers,None)
        if not value or (value["row"],value["column"])!=divmod(i,3):
            raise ValueError("Missing reference number")
        if value["original"]=="both":
            reading = value["shape"]
        elif value["corroborated"]:
            reading = value["shape"]+("*" if value["conflict"] else "")
        else:
            reading = None
        rows[-1].append(reading or "?")
    if next(numbers,None) or len(rows)!=22 or len(rows[-1])!=3:
        raise ValueError("Incomplete archival table")
    return rows


def export(decisions,results):
    image = np.asarray(Image.open(OUT/"page.png").convert("L"))
    rows = transcription(decisions,regions(image))
    lines = ["# Table 24: mass of weighing bottles, empty","",
             "Reference print only: jresv48n1p1_A1b.pdf, page 25. Values in mg.",
             "Not evidence for the degraded scan. A dash is printed; ? means withheld.",
             "An asterisk marks a competing OCR result in the additional views.","",
             "| Pair | First: bottle 3 | 6 | 25 | Second: bottle 3 | 6 | 25 |",
             "| ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for i in range(0,len(rows),2):
        values = [str(i//2+1)]+rows[i]+rows[i+1]
        lines.append("| "+" | ".join(values)+" |")
    lines.extend(["","## Eight original disputes","",
                  "One-based positions. New whole readings only. See [prior audit](review.md).","",
                  "| Row | Column | Shape | Vision | Tesseract |",
                  "| ---: | ---: | --- | --- | --- |"])
    for d in results:
        readings = [" / ".join(v or "?" for v in d[k]) for k in ("vision","words")]
        fields = [str(d["row"]+1),str(d["column"]+1),d["shape"] or "?",*readings]
        lines.append("| "+" | ".join(v.replace("|","\\|") for v in fields)+" |")
    (OUT/"pairs.md").write_text("\n".join(lines)+"\n")


def readings(run=False):
    path = OUT/"enlarged.png"
    items = list(reread(path,run))
    saved = OUT/"recheck-ocr.json"
    inputs = dict(reference_only=True,archive=SHA,detail=digest(path),
                  previous=digest(OUT/"observations.json"))
    if run:
        saved.write_text(json.dumps(dict(inputs=inputs,records=observe(items)),allow_nan=False)+"\n")
    data = json.loads(saved.read_bytes())
    if data["inputs"]!=inputs:
        raise ValueError("Changed archival evidence")
    decisions = [assess(r,t,f) for (r,_,t),f in zip(items,data["records"],strict=True)]
    return inputs,items,decisions


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    inputs,_,decisions = readings(args.run)
    # Join labels only after all the optical and geometry checks finish.
    audit = json.loads((OUT/"audit.json").read_bytes())
    targets = {(t["row"],t["column"]):t for t in audit["targets"] if not t["optical"]}
    results = [d for d in decisions if (d["row"],d["column"]) in targets]
    if len(targets)!=8 or len(results)!=8:
        raise ValueError("Missing reference dispute")
    export(decisions,results)
    for d in results:
        t = targets[d["row"],d["column"]]
        d["matches"] = d["shape"]==t["label"]
        print(d["row"]+1,d["column"]+1,d["shape"],d["corroborated"],d["words"])
    (OUT/"recheck.json").write_text(json.dumps(dict(
        inputs=inputs,results=results),indent=2,allow_nan=False)+"\n")
    if not all(d["corroborated"] and d["matches"] for d in results):
        raise SystemExit("Missing cross-check evidence")
    if args.check and any(d["conflict"] for d in results):
        raise SystemExit("Conflicting whole-cell evidence still requires review")


if __name__ == "__main__":
    main()
