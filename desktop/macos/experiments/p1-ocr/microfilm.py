"""Independent SIM microfilm observations. Never feeds the primary verifier."""
import argparse
from collections import Counter
import re
import hashlib
from io import BytesIO
import json
import zipfile

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from source_reread import capture, line_text, optical
from third_reader import recognizer

OUT = ROOT/"external"
FRAMES = {
    "sim0": ("1949-07_43_1_0042","2d30bd4c0be8a37d39a5da193e09315004630f9c5155a6017e2ef79d3d57f02c"),
    "sim1": ("1952-01_48_1_0024","cb82d17fe3de93e8bfb890f62fe15e3237cdcc726f2de2d06debe8e443ea0a67"),
}


def frame(name):
    suffix,expected = FRAMES[name]
    with zipfile.ZipFile(OUT/(name+".zip")) as archive:
        member, = [s for s in archive.namelist() if s.endswith("_"+suffix+".jp2")]
        data = archive.read(member)
    if hashlib.sha256(data).hexdigest()!=expected:
        raise ValueError("Changed microfilm frame")
    return np.asarray(Image.open(BytesIO(data)))


def crops():
    page = frame("sim1")
    for row in range(22):
        for col in range(3):
            x = round(691+233.5*col-.72*(row//2))
            y = round(1993+84.7*(row//2)+29*(row%2)+col)
            tile = page[y-14:y+14,x-78:x+78]
            if tile.shape!=(28,156):
                raise ValueError("Clipped cell")
            meta = dict(row=row,column=col,box=[x-78,y-14,x+78,y+14],
                        sha=hashlib.sha256(tile.tobytes()).hexdigest())
            yield meta,tile


def prepare(tile):
    # Keep full cell margins and use the same transform for dash rows.
    sharp = cv2.addWeighted(tile,2.4,cv2.GaussianBlur(tile,(0,0),1.7),-1.4,0)
    return cv2.resize(np.pad(sharp,4,constant_values=255),None,fx=2,fy=2,
                      interpolation=cv2.INTER_CUBIC)


def observations(run):
    items = list(crops())
    path = OUT/"film-reads.json"
    if run:
        read = recognizer()
        records = capture([(m,prepare(t)) for m,t in items])
        for r,(_,tile) in zip(records,items,strict=True):
            r["ctc"] = [read(tile),read(prepare(tile))]
        path.write_text(json.dumps(records,allow_nan=False))
    records = json.loads(path.read_bytes())
    for r,(m,_) in zip(records,items,strict=True):
        if any(r[k]!=v for k,v in m.items()):
            raise ValueError("Moved microfilm evidence")
    return records


def readings(r):
    return [s.replace(" ","") for s in (
        *(line_text(v) or "" for v in r["vision"]),
        *(optical(v) or "" for v in r["words"]),
        *(v["text"] for v in r["ctc"]))]


def leader(tile):
    parts = cv2.connectedComponentsWithStats((tile<221).astype(np.uint8))[2][1:]
    return bool(10<=len(parts)<=14 and max(parts[:,3])<=7 and
                max(parts[:,0])-min(parts[:,0])>=120)


def consensus(lines):
    if len(lines)!=6:
        raise ValueError("Missing engine views")
    # One vote per engine, never two votes for two renderings. A comma
    # supports digits only. The exact decimal must occur independently.
    votes = Counter()
    exact = set()
    for a,b in zip(lines[::2],lines[1::2],strict=True):
        valid = {v for v in (a,b) if re.fullmatch(r"[0-9]{4}[.,][0-9]{3}",v)}
        keys = {v.replace(",",".") for v in valid}
        if len(keys)>1:
            return None,True
        votes.update(keys)
        exact.update(v for v in valid if "." in v)
    winners = [v for v,n in votes.items() if n>=2 and v in exact]
    return (winners[0] if len(winners)==1 else None),len(votes)>1


def decide(records):
    proposals = []
    for r,(meta,tile) in zip(records,crops(),strict=True):
        if any(len(r[k])!=2 for k in ("vision","words","ctc")):
            raise ValueError("Incomplete engine evidence")
        lines = readings(r)
        value,conflict = consensus(lines)
        dash = leader(tile)
        if dash:
            if any(re.search("[0-9]",v) for v in lines[:4]) or value or conflict:
                raise ValueError("Number on leader")
            value = "-"
        proposals.append(dict(meta,reads=lines,value=value,conflict=conflict,
                              intact=dash or bool(value and lines[:4]==[value]*4)))
    return proposals


def shape(values):
    if values and len(values)==3:
        if all(depth>=1 and height>=4 for depth,height in values):
            return "tail"
        if all(depth<=0 and height<=5 for depth,height in values):
            return "point"
    return "unknown"


def profile(tile):
    # Compare with the adjacent leading numeral on this line, not the
    # expected column type. Native film pixels, no deconvolution.
    result = []
    for threshold in (150,170,190):
        ink = tile<threshold
        digit = np.where(ink[:,5:22].any(1))[0]
        mark = np.where(ink[15:,22:33].any(1))[0]+15
        if not len(mark) or not len(digit):
            return None
        result.append([int(mark[-1]-digit[-1]),int(len(mark))])
    return result


def spectra():
    image = frame("sim0")
    for row in range(16):
        y = 2590+round(38.65*row)
        for col,x in enumerate((1700,1897)):
            tile = image[y-15:y+18,x:x+90]
            yield 162+2*row+col,profile(tile)


def repair(old,r):
    v = r["value"]
    if not r["intact"] or r["conflict"] or not re.fullmatch(r"[0-9]{4}\.[0-9]{3}",v or ""):
        return old
    if len(r["reads"])!=6 or any(s.replace(",",".")!=v for s in r["reads"][4:]):
        return old
    digits = v.replace(".","")
    return digits if sum(a!=b for a,b in zip(old,digits,strict=True))==1 else old


def cross_read(proposals):
    from primary_register import OUT as PRIMARY, SHA, extract, layout
    prior = json.loads((PRIMARY/"fusion.json").read_bytes())
    if prior["source"]!=SHA or not prior["review_only"] or len(prior["records"])!=46:
        raise ValueError("Invalid primary comparison")
    page = np.asarray(Image.open(BytesIO(extract("pgmraw","-r96"))))
    for i,((m,_),r) in enumerate(zip(layout(page),proposals,strict=True)):
        if (m["row"],m["column"])!=(r["row"],r["column"]):
            raise ValueError("Displaced microfilm row")
        old = prior["records"].get(str(i))
        if m["kind"]=="body":
            if not old or any(old[k]!=m[k] for k in ("row","column","box","pixels")):
                raise ValueError("Changed primary crop")
            r.update(primary=old["draft"],combined=repair(old["draft"],r))
        elif old or r["value"]!="-":
            raise ValueError("Disputed leader position")


def audit(proposals,marks):
    from paired_gate import split
    from primary_register import SHA
    paper, = [p for p in split()[1] if p["sha256"]==SHA]
    truth = [v for row in paper["reference"] for v in row.split()]
    if len(proposals)!=66 or len(truth)!=66 or list(marks)!=list(range(162,194)):
        raise ValueError("Incomplete film comparison")
    hits = []
    intact = []
    digit_hits = 0
    changed = []
    combined = []
    for i,(r,v) in enumerate(zip(proposals,truth,strict=True)):
        if (r["row"],r["column"])!=divmod(i,3):
            raise ValueError("Displaced evidence")
        hits.append(v==r["value"])
        if v!="-":
            if r["primary"]!=r["combined"]:
                changed.append(i)
            combined.append(r["combined"]==v.replace(".",""))
            digit_hits += sum(a==b for a,b in zip(v.replace(".",""),
                              (r["value"] or "").replace(".","")))
        intact.append(hits[-1] and r["intact"] and not r["conflict"])
    def pairs(mask):
        return [i//6+1 for i in range(0,66,6) if all(mask[i:i+6])]
    print("consensus",sum(hits),"digits",digit_hits,"pairs",pairs(hits),"four-read",sum(intact),pairs(intact),
          "digit conflicts",[i for i,r in enumerate(proposals) if r["conflict"]])
    print("cross-scan strings",sum(combined),"changed",changed)
    controls = Counter()
    for i,values in marks.items():
        if i in (183,193):
            print(i,shape(values),values)
        else:
            controls[("point","tail")[i%2],shape(values)] += 1
    print("shape controls",controls)
    (OUT/"film-audit.json").write_text(json.dumps(dict(review_only=True,frames=FRAMES,
        records=proposals,marks=marks,matched_pairs=pairs(hits),intact_pairs=pairs(intact)),
        indent=2,allow_nan=False)+"\n")
    if not all(combined) or not all(intact) or any(shape(marks[i])!="tail" for i in (183,193)) or any(
            label!=call and call!="unknown" for label,call in controls):
        raise SystemExit("Incomplete independent whole reads or conflicting glyphs")


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    records = observations(cli.parse_args().run)
    proposals = decide(records)
    cross_read(proposals)
    audit(proposals,dict(spectra()))
