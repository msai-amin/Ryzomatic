"""Table 24: register the primary PDF's own text against a fresh raster grid."""

import argparse
from collections import defaultdict
import hashlib
from io import BytesIO
import json
import re
import subprocess
from xml.etree import ElementTree

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from display_structure import runs
from paired_gate import digest
from source_reread import OUT, capture


SOURCE = ROOT/"V48.N01.A01.pdf"
SHA = "5d4668028d546e26988d90532174283b736b8c5ad742a7511bf9f078c1c81ac3"
RECORD = OUT/"primary-register.json"
# Supplied table extent and column centers at 96 dpi, not value locations.
CENTERS = (172,239,306)
TOP,BOTTOM = 512,774


def extract(device,*options):
    if digest(SOURCE)!=SHA:
        raise ValueError("Changed primary document")
    return subprocess.check_output([
        "gs","-q","-dSAFER","-dNOPAUSE","-dBATCH","-dFirstPage=25","-dLastPage=25",
        "-sDEVICE="+device,"-sOutputFile=-",*options,str(SOURCE)])


def kind(ink):
    active = np.flatnonzero(ink.any(1))
    groups = runs(ink.any(0))
    if not groups:
        raise ValueError("Blank is not a printed leader")
    width = groups[-1][1]-groups[0][0]
    if (len(active)<=2 and active[-1]-active[0]<=1 and len(groups)>=6
            and width>=.8*ink.shape[1] and all(b-a<=4 for a,b in groups)):
        return "leader"
    if len(active)>=5 and width>=.7*ink.shape[1] and ink.sum()>=60:
        return "body"
    raise ValueError("Ambiguous numeric body or printed leader")


def layout(gray):
    if gray.shape!=(957,811) or set(np.unique(gray))!={0,255}:
        raise ValueError("Expected the bilevel primary page at 96 dpi")
    ink = gray==0
    bands = [(a+TOP,b+TOP) for a,b in runs(ink[TOP:BOTTOM,223:257].sum(1)>=5)]
    # The center column is continuous. Pair spacing must be distinguishable
    # from the gap between weighings, even if one outer column is all dashes.
    if (len(bands)!=22 or any(not 5<=b-a<=8 for a,b in bands)
            or any(not (1<=t-b<=4 if i%2==0 else t-b>=7)
                   for i,((_,b),(t,_)) in enumerate(zip(bands,bands[1:])))):
        raise ValueError("Unstable pair spacing")
    for i,(a,b) in enumerate(bands):
        for j,x in enumerate(CENTERS):
            tile = gray[a:b,x-19:x+19]
            meta = dict(row=i,column=j,box=[x-19,a,x+19,b],kind=kind(tile==0),
                        pixels=hashlib.sha256(tile.tobytes()).hexdigest())
            yield meta,tile


def optical(rows,run):
    # No access to the embedded strings, incumbent drafts or answer key.
    items = []
    for meta,tile in rows:
        if meta["kind"]=="body":
            enlarged = cv2.resize(tile,None,fx=9,fy=9,interpolation=cv2.INTER_CUBIC)
            items.append((meta,np.pad(enlarged,5,constant_values=255)))
    path = OUT/"primary-bilevel.json"
    if run:
        observed = capture(items)
        path.write_text(json.dumps(dict(source=SHA,records=observed),allow_nan=False)+"\n")
    saved = json.loads(path.read_bytes())
    if saved["source"]!=SHA:
        raise ValueError("Changed optical source")
    for (meta,_),record in zip(items,saved["records"],strict=True):
        if (any(record[k]!=v for k,v in meta.items())
                or any(len(record[k])!=2 for k in ("vision","words"))):
            raise ValueError("Changed optical placement or missing view")
    return saved["records"]


def literals(xml):
    lines = defaultdict(list)
    for c in ElementTree.fromstring(xml).iter("char"):
        x,y,r,_ = map(int,c.attrib["bbox"].split())
        # Skip row braces to the left of the first numeric column.
        if not (TOP<=y*4/3<BOTTOM and 108<=x<252):
            continue
        column = min(range(3),key=lambda j:abs((x+r)*2/3-CENTERS[j]))
        lines[y,column].append((x,r,c.attrib["c"]))
    for (y,column),chars in sorted(lines.items()):
        chars.sort()
        value = "".join(c for _,_,c in chars).strip()
        if not value:
            continue
        if (not re.fullmatch(r"[0-9]{4}\. *[0-9]{3}",value)
                or any(not -1<=x-r<=2 for (_,r,_),(x,_,_) in zip(chars,chars[1:]))):
            raise ValueError("Nonliteral or fragmented number: "+repr(value))
        yield dict(column=column,baseline=y*4/3,left=chars[0][0]*4/3,
                   right=chars[-1][1]*4/3,raw=value,value=value.replace(" ",""))


def assign(slots,lines):
    # A single number may be centered vertically on a brace; accept that
    # offset only when the other line is a measured leader, never a blank.
    lines = list(lines)
    # Correct the shared horizontal offset of an OCR column, not each
    # token individually. A loose per-box tolerance hides drift.
    offsets = {}
    for j,center in enumerate(CENTERS):
        shifts = [(v["left"]+v["right"])/2-center for v in lines if v["column"]==j]
        if not shifts or max(shifts)-min(shifts)>6 or max(map(abs,shifts))>13:
            raise ValueError("Unstable text column")
        offsets[j] = float(np.median(shifts))
    mapped = {}
    for line in lines:
        center = (line["left"]+line["right"])/2-offsets[line["column"]]
        if not 24<=line["right"]-line["left"]<=38:
            raise ValueError("Unexpected numeric width")
        options = []
        for s in slots:
            x,t,z,b = s["box"]
            if s["kind"]!="body" or s["column"]!=line["column"]:
                continue
            mate = slots[(s["row"]^1)*3+s["column"]]
            limit = 6 if mate["kind"]=="leader" else 3
            if abs(line["baseline"]-b)<=limit and abs(center-(x+z)/2)<=3:
                options.append((s["row"],s["column"]))
        if len(options)!=1 or options[0] in mapped:
            raise ValueError("Displaced, ambiguous or repeated text")
        mapped[options[0]] = line
    records = []
    for s in slots:
        line = mapped.get((s["row"],s["column"]))
        if (line is None)!=(s["kind"]=="leader"):
            raise ValueError("Text/ink occupancy mismatch")
        records.append(dict(**s,embedded=line,value=line["value"] if line else "-"))
    return records


def register(run=False):
    gray = np.asarray(Image.open(BytesIO(extract("pgmraw","-r96"))))
    rows = list(layout(gray))
    views = optical(rows,run)
    records = assign([m for m,_ in rows],literals(extract("txtwrite","-dTextFormat=0")))
    data = dict(review_only=True,source=SHA,slots=records,views=views)
    if run:
        RECORD.write_text(json.dumps(data,indent=2,allow_nan=False)+"\n")
    if data!=json.loads(RECORD.read_bytes()):
        raise ValueError("Changed primary registration")
    return data


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    report = register(cli.parse_args().run)
    print(len(report["slots"]),"positions;",len(report["views"]),"primary optical crops")
