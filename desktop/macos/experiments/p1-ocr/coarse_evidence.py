"""Recheck withheld decimals against intact OCR and same-scan type samples."""

from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import re

import cv2
import numpy as np
from PIL import Image

from decimal_ocr import confirm, number
from figure_evidence import (ambiguous_tail, candidates, group_conflict, incompatible,
                             prior_conflict, views)
from local_digits import period
from micro_digits import render
from native_cells import optical
from neighbor_bands import single_line
from printed_shapes import compare, patch
from scan_restore import batch, line_text


def specimen(gray):
    x,y,w,h = cv2.boundingRect((gray<132).astype(np.uint8))
    if h >= .67*len(gray) and w <= 1.05*h:
        return patch(gray[y:y+h,x:x+w])


def inventory(image,cells):
    # Only baseline readings, never a newly recovered value, can be a donor.
    banks = defaultdict(list)
    for c in cells:
        if not c["supported"] or not re.fullmatch(r"[0-9]+\.[0-9]+",c["literal"] or ""):
            continue
        gray = np.asarray(image.crop(c["box"]))
        dot = period(gray)
        if not dot:
            continue
        for text,side in zip(c["literal"].split("."),(gray[:,:dot[0]],gray[:,dot[1]:])):
            if len(text)==1 and (glyph:=specimen(side)) is not None:
                banks[c["grid"]].append((c["row"],text,glyph))
    return banks


def orientation(cell,gray,point,bank):
    glyph = specimen(gray[:,point[1]:])
    donors = [(row,t,p) for row,t,p in bank if abs(row-cell["row"])>1]
    if glyph is None or len({t for _,t,_ in donors})!=10:
        return
    scores = compare([glyph,np.rot90(glyph,2)],[p for _,_,p in donors])
    results = []
    for vector in scores:
        # A page may contain many copies of one character in the same row.
        # Require three different rows, and a margin over every other digit.
        text = donors[int(vector.argmax())][1]
        rows = {row for (row,t,_),s in zip(donors,vector) if t==text and s>=.97}
        rival = max(s for (_,t,_),s in zip(donors,vector) if t!=text)
        results.append(dict(text=text,rows=sorted(rows),score=float(vector.max()),
                            margin=float(vector.max()-rival)))
    return results


def renders(r,gray):
    yield from views(r,gray)
    # Recover a smooth intensity transition from a staircase edge.
    # Do not add components or supply a character whitelist.
    smooth = cv2.GaussianBlur(gray,(5,5),.85)
    yield render(smooth,1.,.025,1)
    yield render(smooth,1.1,.035,3)


def propose(cell,coarse):
    text = cell.get("figure_line")
    if not text or not re.fullmatch(r"[0-9]{1,4}\.[0-9]{1,4}",text):
        return
    if (text==coarse["text"] and .8<=coarse["minimum"]<=1) or text==cell.get("probe"):
        return text


def observe(image,before,reader):
    from synthetic_digits import decode
    items = list(candidates(image,before))
    lines = decode(reader,[g for _,g in items])
    tiles = []
    selected = []
    for (r,g),line in zip(items,lines,strict=True):
        r["coarse"] = line
        if propose(before[r["index"]],line):
            selected.append(r)
            tiles.extend(renders(r,g))
    vision = list(batch(tiles))
    if len(vision)!=len(tiles):
        raise ValueError("Incomplete Vision evidence")
    with ThreadPoolExecutor(max_workers=4) as pool:
        words = list(pool.map(single_line,map(Image.fromarray,tiles)))
    for j,r in enumerate(selected):
        r.update(vision=vision[6*j:6*j+6],words=words[6*j:6*j+6])
    return [r for r,_ in items]


def rotation_resolves(cell,r,value,shapes):
    # Never overrule a fused literal, punctuation change, or a sign.
    # An isolated token has no other glyphs to establish its orientation.
    if not shapes or not cell.get("dot") or cell.get("retry"):
        return False
    left,right = value.split(".")
    upright,turned = shapes
    if len(right)!=1 or upright["text"]!=right or turned["text"]==right:
        return False
    if any(len(s["rows"])<3 or s["margin"]<.025 for s in shapes):
        return False
    if abs(r["box"][0]+r["point"][0]-cell["box"][0]-cell["dot"][0])>1:
        return False
    if not confirm(value,cell["dot"],cell.get("digits")):
        return False
    words = cell["vision"]
    if not line_text(words):
        return False
    tokens = [w["text"] for w in words]
    return tokens in ([left+".",turned["text"]],[turned["text"]])


def adjudicate(cell,r,gray,prior,shapes):
    value = propose(cell,r["coarse"])
    if not value:
        return None,"Inconsistent line readings"
    if len(r["vision"])!=6 or len(r["words"])!=6:
        raise ValueError("Incomplete intact OCR")
    if ambiguous_tail(gray,r["point"]):
        return None,"Ambiguous punctuation"
    if any(q and q["line"]["minimum"]>=.8 and incompatible(q["line"]["text"],value)
           for q in prior) or (r["coarse"]["minimum"]>=.8 and incompatible(r["coarse"]["text"],value)):
        return None,"Conflicting model reading"
    if any(group_conflict(groups,value.split(".")) for groups in
           [cell.get("digits")]+[q.get("optical") for q in prior if q]):
        return None,"Conflicting digit group"
    vision = [line_text(v) for v in r["vision"]]
    words = [optical(v) for v in r["words"]]
    if any(incompatible(v,value) for v in vision+words+cell.get("whole_readings",[])):
        return None,"Conflicting whole-cell OCR"
    def matches(obs):
        return sum(number(v)==value for v in obs)
    if prior_conflict(cell,r,value):
        if (rotation_resolves(cell,r,value,shapes) and cell.get("probe")==value
                and matches(vision[:2])==2 and matches(words[:2])==2):
            return value,"Isolated rotation resolved by upright print and intact OCR"
        return None,"Conflicting original"
    if matches(vision[:2]+vision[4:])<2 or not matches(words[:2]+words[4:]):
        return None,"Insufficient intact OCR"
    if (value in (cell.get("agreement"),cell.get("figure_agreement"))
            and r["coarse"]["text"]==value and r["coarse"]["minimum"]>=.8
            and any(q and q["line"]["minimum"]>=.8 and q["line"]["text"]==value for q in prior)):
        return value,"Coarse reader and intact OCR"
    if (shapes and shapes[0]["text"]==value.split(".")[1] and len(shapes[0]["rows"])>=3
            and shapes[0]["margin"]>=.025 and matches(vision[:2])==matches(words[:2])==2
            and confirm(value,cell.get("dot"),cell.get("digits"))):
        return value,"Upright glyph and intact OCR"
    return None,"Insufficient shape support"


def replay(image,before,first,figures,records):
    banks = inventory(image,before)
    prior = [{q["index"]:q for q in source} for source in (first,figures)]
    result = [dict(c) for c in before]
    for (expected,gray),r in zip(candidates(image,before),records,strict=True):
        if any(r[k]!=v for k,v in expected.items()):
            raise ValueError("Changed coarse location")
        i = r["index"]
        cell = result[i]
        references = [d.get(i) for d in prior]
        if not references[1] or any(q and (q["point"]!=r["point"] or q["box"]!=r["box"])
                                    for q in references):
            raise ValueError("Mismatched prior glyphs")
        shapes = orientation(cell,gray,r["point"],banks[cell["grid"]])
        value,reason = adjudicate(cell,r,gray,references,shapes)
        cell.update(coarse=r["coarse"],reason=reason,shapes=shapes)
        if value:
            cell.update(supported=True,literal=value,box=r["box"],coarse_verified=True)
    return result
