"""Reference audit only. This module is never imported by a scan recognizer."""

import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import re
import subprocess

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from display_structure import runs
from native_cells import optical
from neighbor_bands import single_line
from paired_gate import digest
from printed_shapes import classify, patch
from scan_restore import batch, line_text


ARCHIVE = ROOT/"jresv48n1p1_A1b.pdf"
SHA = "c0ec761bdcc7d44ac9a6caa836f623c9d5f0ffe5a7726ab2cd32d0583097deba"
OUT = ROOT/"edition-check"


def regions(gray):
    # Manually designated Table 24 body in the reference-only scan.
    # The page, table rectangle and column count are fixed, not row
    # locations, number of values or the text in any position.
    if gray.shape != (4800,3626):
        raise ValueError("Unexpected reference raster")
    left,top,right,bottom = 730,2612,1710,3890
    band = gray[top:bottom,left+55:right-55] < 190
    rows = [(a+top,b+top) for a,b in runs(band.sum(axis=1)>18) if b-a>=12]
    if not rows or len(rows)%2:
        raise ValueError("Unpaired reference lines")
    edges = np.linspace(left,right,4,dtype=int).tolist()
    for i,(a,b) in enumerate(rows):
        if not 24 <= b-a <= 35:
            raise ValueError("Fragmented reference line")
        for j,(x,z) in enumerate(zip(edges,edges[1:])):
            box = [x+55,a-2,z-55,b+2]
            tile = gray[a-2:b+2,x+55:z-55]
            ink = (tile<165).astype(np.uint8)
            l,t,w,h = cv2.boundingRect(ink)
            # The printed dash is a run of short broken leader strokes.
            strokes = runs(ink.any(axis=0))
            dash = w>120 and 1<=h<=8 and len(strokes)>=5
            yield dict(row=i,column=j,box=box,dash=dash),tile


def crops(tile):
    for level in (None,180):
        ink = tile if level is None else cv2.threshold(tile,level,255,cv2.THRESH_BINARY)[1]
        yield cv2.resize(ink,None,fx=2,fy=2,interpolation=cv2.INTER_CUBIC)


def read(items):
    selected = [(r,g) for r,g in items if not r["dash"]]
    tiles = [v for _,g in selected for v in crops(g)]
    for _,g in selected:
        l,r = separator(g)
        tiles.extend(cv2.resize(part,None,fx=2,fy=2,interpolation=cv2.INTER_CUBIC)
                     for part in (g[:,:l],g[:,r:]))
    vision = list(batch(tiles))
    if len(vision) != len(tiles):
        raise ValueError("Missing reference OCR")
    with ThreadPoolExecutor(max_workers=4) as pool:
        words = list(pool.map(single_line,map(Image.fromarray,tiles)))
    for i,(r,_) in enumerate(selected):
        j = 2*(len(selected)+i)
        r.update(vision=vision[2*i:2*i+2],words=words[2*i:2*i+2])
        r.update(parts_vision=vision[j:j+2],parts_words=words[j:j+2])
    return [r for r,_ in items]


def votes(record):
    if record["dash"]:
        return ["-"],["-"]
    if len(record["vision"])!=2 or len(record["words"])!=2:
        raise ValueError("Incomplete reference observations")
    result = []
    for group in ([line_text(o) for o in record["vision"]],[optical(o) for o in record["words"]]):
        result.append([v.replace(" ","") for v in group if v])
    return result


def literal(record):
    vision,words = votes(record)
    if record["dash"]:
        return "-"
    if vision and words and len(set(vision+words))==1 and re.fullmatch(r"[0-9]+\.[0-9]+",vision[0]):
        return vision[0]


def separator(tile):
    # The print in this reference table uses four lining digits and
    # three fractional figures. Require an observed period between them.
    ink = tile < 185
    cols = np.flatnonzero(ink.any(axis=0))
    if not len(cols):
        raise ValueError("No ink")
    start,span = cols[0],cols[-1]+1-cols[0]
    marks = [(l,r) for l,r in runs(ink.any(axis=0))
             if .48*span<l-start<.60*span and r-l<.06*span
             and not ink[:int(.6*len(tile)),l:r].any()]
    if len(marks)!=1:
        raise ValueError("No unique point")
    return marks[0]


def glyph_windows(tile):
    l,r = separator(tile)
    cols = np.flatnonzero((tile<185).any(0))
    span = cols[-1]+1-cols[0]
    pitch = span/8
    centers = [l-.03*span-(3.5-j)*pitch for j in range(4)]
    centers += [r+.065*span+(.5+j)*pitch for j in range(3)]
    return [tile[:,max(0,round(c-pitch/2)):round(c+pitch/2)] for c in centers]


def glyphs(tile):
    return [patch(g) for g in glyph_windows(tile)]


def shape_readings(items):
    tiles = [None if rec["dash"] else glyphs(tile) for rec,tile in items]
    donors = []
    for (rec,_),chars in zip(items,tiles,strict=True):
        value = literal(rec)
        if chars and value and re.fullmatch(r"[0-9]{4}\.[0-9]{3}",value):
            donors.append((rec["row"]//2,list(zip(value.replace(".",""),chars,strict=True))))
    for (rec,_),chars in zip(items,tiles,strict=True):
        bank = [item for pair,examples in donors if pair != rec["row"]//2 for item in examples]
        evidence = classify(chars,bank)
        value = None
        if evidence and all(d["similarity"]>=.90 and d["gap"]>0 for d in evidence):
            text = "".join(d["digit"] for d in evidence)
            value = text[:4]+"."+text[4:]
        yield dict(optical=literal(rec),shape=value,characters=evidence)


def status(rec):
    if rec["optical"]:
        return "both"
    vision,words = votes(rec)
    if len(rec["parts_vision"])!=2 or len(rec["parts_words"])!=2:
        raise ValueError("Missing group evidence")
    parts = [line_text(o) for o in rec["parts_vision"]]
    other = [optical(o) for o in rec["parts_words"]]
    if (not rec["shape"] or parts != rec["shape"].split(".")
            or not any(other) or any(b and b!=a for a,b in zip(parts,other))):
        return "unresolved"
    if any(t!=rec["shape"] for t in vision+words):
        return "competing whole reading"
    return "partial whole evidence"


def write_review(targets):
    lines = ["# Table 24: second reading of the reference print","",
             "Page 25, empty bottle masses. Positions are one-based.",
             "The 44 primary scan values below are still withheld.",
             "Shape matching excludes both rows of the target weighing.",
             "This is a machine audit, not an independent human transcription.","",
             "| Row | Column | Label | Shape | Whole Vision | Whole Tesseract | Split Vision | Split Tesseract | Status |",
             "| ---: | ---: | --- | --- | --- | --- | --- | --- | --- |"]
    for r in targets:
        vision,words = votes(r)
        values = [str(r["row"]+1),str(r["column"]+1),r["label"],r["shape"] or "",
                  " / ".join(vision)," / ".join(words),
                  " + ".join(line_text(v) or "?" for v in r["parts_vision"]),
                  " + ".join(optical(v) or "?" for v in r["parts_words"]),r["status"]]
        lines.append("| "+" | ".join(v.replace("|","\\|") for v in values)+" |")
    (OUT/"review.md").write_text("\n".join(lines)+"\n")


def report(readings,strict):
    # Join by coordinate only after all transcriptions are final.
    from figure_gate import REPORTS
    from paired_gate import split
    paper, = [p for p in split()[1] if p.get("reference_sha256")==SHA]
    pages = json.loads((REPORTS/"checkpoint.json").read_bytes())["pages"]
    baseline, = [r for r in pages if r["mode"]=="real" and r["source"]==paper["sha256"]]
    expected = [v for row in paper["reference"] for v in row.split()]
    targets = []
    for rec,slot,ref in zip(readings,baseline["slots"],expected,strict=True):
        if any(rec[k]!=slot[k] for k in ("row","column")) or ref!=slot["expected"]:
            raise ValueError("Reference alignment changed")
        if rec["dash"] != (ref=="-"):
            raise ValueError("Reference dash alignment changed")
        if slot["result"] == "missing":
            rec["status"] = status(rec)
            rec["label"] = ref
            targets.append(rec)
    if len(targets)!=44:
        raise ValueError("Expected the previous 44 withheld positions")
    optical_count = sum(t["optical"]==t["label"] for t in targets)
    shape_count = sum(t["shape"]==t["label"] for t in targets)
    print(Counter(t["status"] for t in targets))
    write_review(targets)
    (OUT/"audit.json").write_text(json.dumps(dict(reference_only=True,targets=targets),
                                             allow_nan=False,indent=2)+"\n")
    print("Reference only:",len(targets),"dual OCR",optical_count,"shape",shape_count)
    if any(t["shape"]!=t["label"] or t["optical"] not in (None,t["label"])
           or t["status"]=="unresolved" for t in targets):
        raise SystemExit("Unresolved reference discrepancy")
    if strict and optical_count != len(targets):
        raise SystemExit("Reference-only review: not all whole readings independently confirmed")


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    OUT.mkdir(exist_ok=True)
    if digest(ARCHIVE)!=SHA:
        raise ValueError("Changed reference document")
    path = OUT/"page.png"
    saved = OUT/"observations.json"
    if args.run:
        subprocess.run(["pdftoppm","-f","25","-l","25","-singlefile","-scale-to","4800",
                        "-gray","-png",str(ARCHIVE),str(path.with_suffix(""))],check=True)
    image = np.asarray(Image.open(path).convert("L"))
    inputs = dict(document=SHA,raster=digest(path),reference_only=True)
    if args.run:
        records = read(list(regions(image)))
        saved.write_text(json.dumps(dict(inputs=inputs,records=records),allow_nan=False)+"\n")
    data = json.loads(saved.read_bytes())
    if data["inputs"] != inputs:
        raise ValueError("Mismatched audit raster")
    items = []
    for (box,tile),record in zip(regions(image),data["records"],strict=True):
        if any(box[k]!=record[k] for k in box):
            raise ValueError("Displaced reference reading")
        items.append((record,tile))
    report([dict(rec,**value) for (rec,_),value in zip(items,shape_readings(items),strict=True)],
           args.check)


if __name__ == "__main__":
    main()
