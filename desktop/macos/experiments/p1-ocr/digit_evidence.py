"""Require a measured point, two synthetic probes and independent OCR witnesses."""

import re
from concurrent.futures import ThreadPoolExecutor

import cv2
import numpy as np
from PIL import Image

from binary_rows import extend
from decimal_ocr import confirm, number
from local_digits import descender, localize, period
from micro_digits import conflicts, render
from neighbor_bands import single_line
from scan_restore import batch, line_text


def separate(group):
    # Split near regular tabular pitch, preferring whitespace between
    # adjacent glyphs. Never remove original pixels or hint the OCR.
    h,w = group.shape
    mass = (group < 130).sum(axis=0)
    cols = np.flatnonzero(mass)
    if not len(cols):
        return group
    start,end = int(cols[0]),int(cols[-1])+1
    n = round((end-start)/(.625*h))
    if n <= 1:
        return group
    pitch = (end-start)/n
    cuts = []
    for i in range(1,n):
        center = start+i*pitch
        span = range(round(center-.21*pitch),round(center+.21*pitch)+1)
        cuts.append(min(span,key=lambda k:mass[k-1]+mass[k]+.2*abs(k-center)))
    return np.hstack([np.pad(a,((0,0),(1,1)),constant_values=255)
                      for a in np.split(group,cuts,axis=1)])


def agreement(record):
    line = record["line"]
    if not .8 <= line["minimum"] <= 1 or not re.fullmatch(r"[0-9]{1,4}\.[0-9]{1,4}",line["text"]):
        return
    if len(record["groups"]) != 2:
        return
    for part,views in zip(line["text"].split("."),record["groups"],strict=True):
        if len(views) != 2 or any(v["text"] != part or not 0 <= v["minimum"] <= 1 for v in views):
            return
        if max(v["minimum"] for v in views) < .8:
            return
    return line["text"]


def decision(cell, record):
    value = agreement(record)
    if not value:
        return None,"Line or digit-group disagreement or low score"
    prefix = value.split(".")[0]
    # Only discount a prefix-only crop when the original rectangle
    # demonstrably excluded ink at the end of this same fraction.
    x,_,right,_ = record["box"]
    clipped = (cell.get("local_box") == record["box"] and cell.get("dot") and cell.get("rect")
               and right > cell["rect"][2]
               and abs(x+record["point"][0]-cell["box"][0]-cell["dot"][0]) <= 1)
    for obs in (cell["vision"],cell.get("retry")):
        text = line_text(obs)
        if clipped and text == prefix:
            continue
        if text and (any(c in text for c in ",+-%\u2212") or number(text) not in (None,value)):
            return None,"Original punctuation or numeric conflict"
    prior = cell.get("digits")
    if clipped and prior and x-cell["box"][0] >= .5*(record["box"][3]-record["box"][1]):
        # A verified local rule can contribute a separate vertical bar
        # token. Never strip a token fused to a digit or a sign.
        prior = [[r[1:] if len(r)==2 and r[0][0]=="|" and r[1][0]==prefix else r
                  for r in prior[0]],*prior[1:]]
    if conflicts(value,prior) or conflicts(value,record["optical"]):
        return None,"Conflicting optical digit group"
    if confirm(value,record["point"],record["optical"]):
        return value,"Both groups confirmed by Tesseract"
    # If Tesseract abstained, require both Vision views on each separate
    # group and stricter scores from every probe, including the weak view.
    if min([record["line"]["minimum"]]+[v["minimum"] for g in record["groups"] for v in g]) < .95:
        return None,"No optical confirmation at required scores"
    if all(len(obs)==2 and all(line_text(o)==part for o in obs)
           for part,obs in zip(value.split("."),record["vision"],strict=True)):
        return value,"Both groups confirmed by both Vision views"
    return None,"Insufficient independent digit agreement"


def decide(cell, record):
    return decision(cell,record)[0]


def pending(image, cells):
    for i,c in enumerate(cells):
        if c["supported"]:
            continue
        box = c.get("local_box",c["box"])
        x,y,r,b = box
        if not 10 <= b-y <= 32 or not b-y <= r-x <= 8*(b-y):
            continue
        gray = np.asarray(image.crop(box))
        mark = period(gray)
        if mark:
            yield dict(index=i,box=box,point=mark),gray


def split_images(record, gray):
    x,z = record["point"]
    return gray[:,:x],gray[:,z:]


def infer(items, readers,extra=()):
    from synthetic_digits import decode
    gray = [g for _,g in items]
    parts = [a for record,g in items for view in (g,cv2.GaussianBlur(g,(3,3),1.))
             for a in split_images(record,view)]
    lines = decode(readers["lines"],gray)
    groups = decode(readers["groups"],parts,True)
    candidates = []
    for i,((record,g),line) in enumerate(zip(items,lines,strict=True)):
        a,b,c,d = groups[4*i:4*i+4]
        record.update(line=line,groups=[[a,c],[b,d]])
        if agreement(record) or record["index"] in extra:
            candidates.append((record,g))

    def optical(item):
        record,g = item
        record["optical"] = []
        for group in split_images(record,g):
            spaced = separate(group)
            record["optical"].append([single_line(Image.fromarray(render(spaced,*v)))
                                      for v in ((1.1,.05,3),(1.15,.06,5),(1,.07,5))])

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(optical,candidates))
    tiles = [render(part,*v) for rec,g in candidates for part in split_images(rec,g)
             for v in ((1.1,.05,3),(1,.07,5))]
    observations = list(batch(tiles))
    if len(observations) != 4*len(candidates):
        raise ValueError("Incomplete Vision evidence")
    for j,(record,_) in enumerate(candidates):
        record["vision"] = [observations[j*4:j*4+2],observations[j*4+2:j*4+4]]
    return [rec for rec,_ in items]


def evaluate(image, before, readers=None, evidence=None):
    cells = extend(np.asarray(image),localize(image,before))
    items = list(pending(image,cells))
    if evidence is None:
        evidence = infer([(dict(rec),g) for rec,g in items],readers)
    for (expected,gray),record in zip(items,evidence,strict=True):
        if any(expected[k] != record[k] for k in expected):
            raise ValueError("Changed digit location")
        if agreement(record) and ([len(v) for v in record["optical"]] != [3,3]
                                  or [len(v) for v in record["vision"]] != [2,2]):
            raise ValueError("Missing independent support")
        cell = cells[record["index"]]
        value,cell["reason"] = decision(cell,record)
        cell["probe"] = record["line"]["text"]
        cell["agreement"] = agreement(record)
        if value and descender(gray,record["point"]):
            cell["reason"] = "Possible comma below baseline"
        elif value:
            cell.update(literal=value,supported=True,box=record["box"],decoded=True)
    return cells,evidence
