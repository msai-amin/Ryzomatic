"""Punctuation on document-disjoint printed tables, not synthetic scan bursts."""

import argparse
from collections import Counter
import json
from pathlib import Path
import subprocess

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from display_structure import runs
from paired_gate import digest, split
from print_witness import recheck_mark


OUT = ROOT/"physical-marks"
MANIFEST = Path(__file__).with_name("physical-marks.json")
SHA = "8e31586780f4271d29dd4ce62f6beb15123925298f23cf4eacf6877d2b4f0bc3"
SCALE = 6


def render(paper,run):
    source = OUT/Path(paper["source"]).name
    if digest(source)!=paper["sha256"]:
        raise ValueError("Changed physical scan")
    path = OUT/(source.stem+"-"+str(paper["page"])+".png")
    if run:
        page = str(paper["page"])
        subprocess.run(["pdftoppm","-f",page,"-l",page,"-scale-to",str(1150*SCALE),
                        "-png","-gray","-singlefile",str(source),str(path.with_suffix(""))],
                       check=True)
    with Image.open(path) as im:
        if max(im.size)!=1150*SCALE:
            raise ValueError("Changed render scale")
        gray = np.asarray(im.convert("L"))
        if paper.get("clockwise"):
            gray = cv2.rotate(gray,cv2.ROTATE_90_CLOCKWISE)
        return gray,digest(path)


def tiles(gray,regions):
    for region in regions:
        y,b = [n*SCALE for n in region["y"]]
        columns = [(x*SCALE,z*SCALE) for x,z in region["columns"]]
        # Use the aggregate ink of all supplied columns. No punctuation
        # labels or predicted strings are used to determine row positions.
        mass = sum((gray[y:b,x:z]<150).sum(1) for x,z in columns)
        lines = [(l,r) for l,r in runs(mass>=5,3) if r-l>=3*SCALE]
        if len(lines)<region["rows"]:
            # Closely set type can leave no fully empty scanline below
            # a descender. Split at the ink minimum between digit bodies.
            bodies = [(l,r) for l,r in runs(mass>=.1*mass.max(),3) if r-l>=3*SCALE]
            if len(bodies)==region["rows"]:
                lines = bodies
                edges = [y]
                for first,second in zip(lines,lines[1:]):
                    gap = mass[first[1]:second[0]]
                    cuts = np.flatnonzero(gap==gap.min())
                    edges.append(y+first[1]+int(cuts[len(cuts)//2]))
                edges.append(b)
        else:
            edges = [y]+[y+(p[1]+q[0])//2 for p,q in zip(lines,lines[1:])]+[b]
        if len(lines)!=region["rows"]:
            raise ValueError(f"Expected {region['rows']} rows, observed {len(lines)}")
        for t,d in zip(edges,edges[1:]):
            for x,z in columns:
                yield [x,t,z,d],gray[t:d,x:z]


def mark_at(tile,level):
    ink = (tile<level).astype(np.uint8)
    start,y,span,h = cv2.boundingRect(ink)
    if h<12:
        return
    # The comma head and a detached tail can occupy the same horizontal
    # interval. Measure all ink in the interval, not just one component.
    marks = []
    for x,z in runs(ink.any(0),max(1,round(h*.04))):
        _,t,w,d = cv2.boundingRect(ink[:,x:z])
        if (x-start>=.3*h and start+span-z>=.3*h and t>=y+.5*h
                and .06*h<=d<=.5*h and .055*h<=w<=.35*h):
            marks.append((x,t,w,d))
    if len(marks)!=1:
        return
    x,t,w,d = marks[0]
    sides = [cv2.boundingRect(a) for a in (ink[:,:x],ink[:,x+w:])]
    if any(width<h*.3 or height<h*.65 for _,_,width,height in sides):
        return
    depth = t+d-max(top+height for _,top,_,height in sides)
    if depth>=.05*h and d>=1.25*w:
        return "tail",x,x+w
    if -.10*h<=depth<=.04*h and .7<=d/w<=1.45:
        return "point",x,x+w


def read_mark(tile):
    views = [v for level in (110,145,170) if (v:=mark_at(tile,level))]
    if len(views)<2 or len({v[0] for v in views})!=1:
        return "unknown"
    if max(v[1] for v in views)>=min(v[2] for v in views):
        return "unknown"
    return views[0][0]


def inspect(tile):
    x,y,w,h = cv2.boundingRect((tile<145).astype(np.uint8))
    if not h:
        raise ValueError("Empty physical crop")
    low = cv2.resize(tile[y:y+h,x:x+w],(round(20*w/h),20),interpolation=cv2.INTER_AREA)
    compact,physical = read_mark(low),read_mark(tile)
    votes = {compact,physical}-{"unknown"}
    return dict(previous=recheck_mark(low,tile),compact=compact,physical=physical,
                combined=votes.pop() if len(votes)==1 else "unknown")


def labels(regions):
    for region in regions:
        if len(region["marks"])!=len(region["columns"]):
            raise ValueError("Missing column labels")
        for i in range(region["rows"]):
            for s in region["marks"]:
                if len(s) not in (1,region["rows"]):
                    raise ValueError("Missing mark reference")
                yield {".":"point",",":"tail","-":"integer"}[s[i%len(s)]]


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    if digest(MANIFEST)!=SHA:
        raise ValueError("Changed physical references")
    seen = {p.get(k) for papers in split() for p in papers for k in ("sha256","reference_sha256")}
    reports = []
    for paper in json.loads(MANIFEST.read_bytes()):
        key = paper["sha256"]
        if key in seen:
            raise ValueError("Overlapping physical documents")
        seen.add(key)
        gray,raster = render(paper,args.run)
        items = [dict(box=box,**inspect(tile)) for box,tile in tiles(gray,paper["regions"])]
        stats = {k:Counter() for k in ("previous","compact","physical","combined")}
        for item,label in zip(items,labels(paper["regions"]),strict=True):
            item["expected"] = label
            for method,counts in stats.items():
                counts[label+"_"+item[method]] += 1
        print(paper["table"],len(items),stats,flush=True)
        reports.append(dict(source=key,raster=raster,records=items,counts=stats,
                            holdout=paper.get("holdout",False)))
    totals = {k:sum((r["counts"][k] for r in reports),Counter()) for k in stats}
    print("All",totals)
    path = OUT/"checkpoint.json"
    result = dict(manifest=SHA,reports=reports,totals=totals,review_only=True)
    if not args.run and json.loads(path.read_bytes())!=result:
        raise ValueError("Changed physical replay")
    if args.run:
        path.write_text(json.dumps(result,indent=2)+"\n")
    if args.check and totals["combined"]!=Counter(point_point=139,tail_tail=152,integer_unknown=12):
        raise SystemExit("Incomplete or incorrect physical punctuation; withhold ambiguous marks")


if __name__=="__main__":
    main()
