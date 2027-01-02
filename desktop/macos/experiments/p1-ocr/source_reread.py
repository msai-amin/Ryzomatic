"""Separate same-PDF acquisition experiment on real paired pages only."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from coarse_gate import RESULTS, coarse_trials
from decimal_ocr import number
from digit_gate import write_audit
from figure_evidence import candidates, incompatible
from figure_gate import verify_retained
from native_cells import optical
from neighbor_bands import single_line
from paired_gate import digest, score
from print_witness import punctuation
from scan_restore import batch, line_text


OUT = ROOT/"print-check"


def detail(paper,path,run):
    source = ROOT/Path(paper["source"]).name
    if digest(source)!=paper["sha256"]:
        raise ValueError("Primary scan changed")
    if run:
        page = str(paper["page"])
        subprocess.run(["pdftoppm","-f",page,"-l",page,"-singlefile","-scale-to","7800",
                        "-gray","-png",str(source),str(path.with_suffix(""))],check=True)
    return Image.open(path).convert("L")


def registered(image,large,box,low):
    sx,sy = large.width/image.width,large.height/image.height
    if abs(sx-sy)>.01 or not 2.9<sx<3.1:
        raise ValueError("Incompatible PDF page extents")
    x,y,z,b = box
    bounds = [round(sx*x)-5,round(sy*y)-5,round(sx*z)+5,round(sy*b)+5]
    if min(bounds)<0 or bounds[2]>large.width or bounds[3]>large.height:
        return
    fine = np.asarray(large.crop(bounds))
    aligned = cv2.resize(fine[5:-5,5:-5],low.shape[::-1],interpolation=cv2.INTER_AREA)
    if not aligned.std() or not low.std():
        return
    agreement = float(np.corrcoef(low.ravel(),aligned.ravel())[0,1])
    if agreement>=.85:
        return dict(bounds=bounds,correlation=round(agreement,6),mark=punctuation(low,fine)),fine


def locations(image,large,before):
    for r,low in candidates(image,before):
        if not before[r["index"]].get("figure_line"):
            continue
        match = registered(image,large,r["box"],low)
        if match:
            meta,fine = match
            yield dict(r,**meta),fine


def capture(items):
    tiles = []
    for _,tile in items:
        # Vision's batch contact sheet reserves 82 rows per view.
        for height in (min(len(tile),76),min(round(.8*len(tile)),60)):
            scale = height/len(tile)
            tiles.append(cv2.resize(tile,None,fx=scale,fy=scale,interpolation=cv2.INTER_AREA))
    vision = list(batch(tiles))
    if len(vision)!=len(tiles):
        raise ValueError("Missing second-render observations")
    with ThreadPoolExecutor(max_workers=4) as pool:
        words = list(pool.map(single_line,map(Image.fromarray,tiles)))
    return [dict(r,vision=vision[2*i:2*i+2],words=words[2*i:2*i+2])
            for i,(r,_) in enumerate(items)]


def decision(c,r):
    if len(r["vision"])!=2 or len(r["words"])!=2:
        raise ValueError("Incomplete whole-cell evidence")
    value = c.get("figure_agreement")
    if (not value or value!=c.get("probe") or r["mark"]!="point"
            or not re.fullmatch(r"[0-9]+\.[0-9]+",value)):
        return
    original = [line_text(c["vision"]),line_text(c.get("retry"))]
    if any(text and re.search(r"[+%\u2212-]",text) for text in original):
        return
    left,right = value.split(".")
    if any(number(line_text(v))!=value for v in r["vision"]):
        return
    if any(number(optical(v))!=value for v in r["words"]):
        return
    earlier = c.get("whole_readings",[])
    if (len(earlier)!=8 or any(incompatible(v,value) for v in earlier)
            or any(sum(number(v)==value for v in group)<2 for group in (earlier[:4],earlier[4:]))):
        return
    # Do not silently discard an earlier conflicting number. A one-glyph
    # fraction must also match independently supported page specimens.
    if any(incompatible(text,value) for text in original):
        if not c.get("shapes") or len(right)!=1:
            return
        shape = c["shapes"][0]
        if (shape["text"]!=right or len(set(shape["rows"]))<3 or shape["margin"]<.025
                or shape["score"]<.97):
            return
        for text in original:
            if text and text!=left+"." and not re.fullmatch(left+r"[.,] *[0-9]",text):
                return
    return value


def reread(paper,png,before,run):
    page = OUT/(png.stem+"-detail.png")
    image = Image.open(png).convert("L")
    large = detail(paper,page,run)
    items = list(locations(image,large,before))
    inputs = dict(source=paper["sha256"],page=paper["page"],raw=digest(png),fine=digest(page),
                  previous=digest(RESULTS/("real-"+png.stem+".json")),review_only=True)
    path = OUT/(png.stem+"-observations.json")
    if run:
        path.write_text(json.dumps(dict(inputs=inputs,records=capture(items)),allow_nan=False)+"\n")
    saved = json.loads(path.read_bytes())
    if saved["inputs"]!=inputs:
        raise ValueError("Changed source or observations")
    after = [dict(c) for c in before]
    # Never remove an incumbent silently. A tail on an earlier decimal
    # blocks the entire trial and requires re-adjudicating that crop.
    for c in before:
        if c["supported"] and "." in c["literal"]:
            match = registered(image,large,c["box"],np.asarray(image.crop(c["box"])))
            if match and match[0]["mark"]=="tail":
                raise ValueError("Earlier decimal has a source tail: "+str(c["box"]))
    for (expected,_),r in zip(items,saved["records"],strict=True):
        if any(expected[k]!=r[k] for k in expected):
            raise ValueError("Misregistered source crop")
        c = after[r["index"]]
        value = decision(c,r)
        if value:
            c.update(literal=value,box=r["box"],supported=True,source_reread=r,
                     prior_reason=c.get("reason"),reason="Registered source reread: both engines")
    return after


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    OUT.mkdir(exist_ok=True)
    reports = []
    for paper,mode,png,size,old,before in coarse_trials():
        active = mode=="real" and bool(paper.get("pair_starts"))
        after = reread(paper,png,before,args.run) if active else before
        result = score(paper,size,before,after)
        verify_retained(score(paper,size,old,before),result)
        result.update(mode=mode,source=paper["sha256"])
        result["blocked"] |= result["regions"]!=result["values"]
        reports.append(result)
        if active:
            write_audit(paper,result,OUT)
            print(png.stem,result["counts"],"gains",result["gained"],
                  "pairs",sum(p["exact"] for p in result["pairs"]),flush=True)
    blocked = any(r["blocked"] for r in reports)
    (OUT/"checkpoint.json").write_text(json.dumps(dict(
        review_only=True,blocked=blocked,pages=reports),indent=2,allow_nan=False)+"\n")
    if args.check and blocked:
        raise SystemExit("Incomplete source readings or paired transcription")


if __name__ == "__main__":
    main()
