"""Unprompted full-cell retries. No table values, templates or neighboring text."""

from concurrent.futures import ThreadPoolExecutor

import cv2
import numpy as np
from PIL import Image

from decimal_ocr import confirm, number
from digit_evidence import agreement, infer, separate
from local_digits import descender, period
from micro_digits import render
from native_cells import optical
from neighbor_bands import single_line
from scan_restore import batch, line_text


def alternative_point(gray):
    # Old-style numerals can extend *below* the punctuation baseline.
    # Demand clean ink on both sides and a stable compact mark at all cuts.
    h,w = gray.shape
    low,high = np.percentile(gray,[5,95])
    if high-low < 45:
        return
    pad = max(2,round(.1*h))
    points = []
    for cut in (.4,.5,.6):
        ink = (gray < low+cut*(high-low)).astype(np.uint8)
        stats = cv2.connectedComponentsWithStats(ink,connectivity=4)[2][1:].tolist()
        marks = []
        for x,y,a,b,n in stats:
            z = x+a
            if min(x,w-z) < .4*h or ink[:,x-1:z+1].sum() != n:
                continue
            raised = (.09*h <= a <= .32*h and .09*h <= b <= .28*h
                      and .6 <= a/b <= 1.8 and n >= .64*a*b
                      and y >= .49*h and .67*h <= y+b <= .91*h)
            # A fragmented digit can resemble a second dot. Only keep
            # the baseline mark if whitespace separates both edges.
            isolated = (.09*h <= a <= .4*h and .09*h <= b <= .4*h
                        and .4 <= a/b <= 3 and n >= .59*a*b and y >= .6*h
                        and y+b >= .8*h and ink[:,x-pad:z+pad].sum() == n)
            if raised or isolated:
                marks.append((x,z))
        if len(marks) != 1:
            return
        x,z = marks[0]
        for side in (ink[:,:x],ink[:,z:]):
            rows = np.flatnonzero(side.any(axis=1))
            if len(rows) < .55*h or rows[-1]+1 < .67*h:
                return
        points.append(marks[0])
    if all(max(edge)-min(edge) <= 1 for edge in zip(*points)):
        return list(points[1])


def candidates(image,cells):
    for index,cell in enumerate(cells):
        if cell["supported"]:
            continue
        box = cell.get("local_box",cell["box"])
        x,y,r,b = box
        if not 10 <= b-y <= 32 or not b-y <= r-x <= 8*(b-y):
            continue
        gray = np.asarray(image.crop(box))
        dot = period(gray)
        point = dot or alternative_point(gray)
        if point and not descender(gray,point):
            yield dict(index=index,box=box,point=point,alternative=not dot),gray


def views(record,g):
    x,z = record["point"]
    spaced = np.hstack((separate(g[:,:x]),g[:,x:z],separate(g[:,z:])))
    for image in (g,spaced):
        gray = cv2.normalize(image,None,0,255,cv2.NORM_MINMAX)
        yield render(gray,.85,.04,3)
        yield render(gray,1.25,.05,3)


def observe(items,prior,readers):
    extra = {i for i,r in prior.items() if agreement(r)}
    records = infer([(dict(r),g) for r,g in items],readers,extra)
    selected = [(r,g) for r,(_,g) in zip(records,items,strict=True)
                if agreement(r) or r["index"] in extra]
    tiles = [v for r,g in selected for v in views(r,g)]
    vision = list(batch(tiles))
    if len(vision) != len(tiles):
        raise ValueError("Missing full-cell Vision result")
    with ThreadPoolExecutor(max_workers=4) as pool:
        words = list(pool.map(single_line,map(Image.fromarray,tiles)))
    for j,(r,_) in enumerate(selected):
        r.update(whole_vision=vision[4*j:4*j+4],whole_optical=words[4*j:4*j+4])
    return records


def ambiguous_tail(gray,point):
    # When the ink reaches neither the bottom of the line nor the high
    # punctuation baseline of text figures, a short comma can look square.
    x,z = point
    lo,hi = np.percentile(gray,[5,95])
    ink = gray < (lo+hi)/2
    rows = np.flatnonzero(ink[:,x:z].any(axis=1))
    if not len(rows):
        return True
    bottom = rows[-1]+1
    sides = np.flatnonzero(ink[:,:x].any(axis=1) | ink[:,z:].any(axis=1))
    if not len(sides):
        return True
    h = sides[-1]+1-sides[0]
    bottom -= sides[0]
    return (.81*h < bottom < .96*h or
            (bottom <= .81*h and len(rows) > .25*h))


def incompatible(text,expected):
    if not text:
        return False
    if any(c in text for c in ",+-%\u2212"):
        return True
    compact = text.replace(" ","")
    return (compact.endswith(".") and compact[:-1].isdigit()
            or number(compact) not in (None,expected))


def prior_conflict(cell,r,value):
    prefix,fraction = value.split(".")
    x,_,right,_ = r["box"]
    aligned = cell.get("dot") and abs(x+r["point"][0]-cell["box"][0]-cell["dot"][0]) <= 1
    clipped = (aligned and cell.get("local_box") == r["box"] and cell.get("rect")
               and right > cell["rect"][2])
    digits = cell.get("digits")
    for raw in (cell["vision"],cell.get("retry")):
        text = line_text(raw)
        if clipped and text in (prefix,prefix+"."):
            continue
        # An isolated suffix counts only when *both* original groups
        # independently read correctly at the very same visible point.
        if aligned and text == fraction and confirm(value,cell["dot"],digits):
            continue
        if incompatible(text,value):
            return True
    return False


def group_conflict(groups,parts):
    if not groups:
        return False
    return len(groups) != len(parts) or any(
        incompatible(optical(obs),part)
        for readings,part in zip(groups,parts,strict=True) for obs in readings)


def decide(cell,r,previous,gray):
    candidate = agreement(r)
    earlier = agreement(previous) if previous else None
    if not (candidate or earlier):
        return None,"No reliable line and split agreement"
    if (len(r["whole_vision"]) != 4 or len(r["whole_optical"]) != 4 or
            [len(v) for v in r["optical"]] != [3,3] or [len(v) for v in r["vision"]] != [2,2]):
        raise ValueError("Incomplete full-cell or split observations")
    value = candidate or earlier
    if any(probe and probe["line"]["minimum"] >= .8 and
           incompatible(probe["line"]["text"],value) for probe in (previous,r)):
        return None,"Conflicting line probes"
    if ambiguous_tail(gray,r["point"]):
        return None,"Uncertain punctuation baseline"
    if prior_conflict(cell,r,value):
        return None,"Conflicting original reading"
    parts = value.split(".")
    if any(group_conflict(groups,parts) for groups in
           (cell.get("digits"),r["optical"],(previous or {}).get("optical"))):
        return None,"Conflicting split reading"
    primary = [line_text(v) for v in r["whole_vision"]]
    other = [optical(v) for v in r["whole_optical"]]
    if any(incompatible(v,value) for v in primary+other):
        return None,"Conflicting whole-cell reading"
    if not all(number(v) == value for v in primary[:2]):
        return None,"Unconfirmed whole-cell views"
    if any(number(v) == value for v in other):
        return value,"Full Vision and Tesseract agreement"
    # When Tesseract cannot read the line, require both full and split
    # probes, all Vision line views and a Tesseract witness on the crop.
    if any(incompatible(line_text(v),part)
           for obs,part in zip(r["vision"],parts,strict=True) for v in obs):
        return None,"Conflicting isolated Vision reading without full Tesseract"
    if (earlier == candidate and all(number(v) == value for v in primary)
            and any(optical(v) == p for obs,p in zip(r["optical"],parts,strict=True) for v in obs)):
        return value,"Dual probe, whole Vision and split Tesseract agreement"
    return None,"Missing independent optical support"


def retry(image,before,prior,observations):
    cells = [dict(c) for c in before]
    old = {r["index"]:r for r in prior}
    for (expected,gray),r in zip(candidates(image,before),observations,strict=True):
        if any(r[k] != expected[k] for k in expected):
            raise ValueError("Changed figure location")
        index = r["index"]
        cell = cells[index]
        previous = old.get(index)
        if previous and any(previous[k] != r[k] for k in ("box","point")):
            raise ValueError("Split evidence does not refer to the same ink")
        value,cell["reason"] = decide(cell,r,previous,gray)
        cell.update(figure_line=r["line"]["text"],figure_agreement=agreement(r))
        cell["whole_readings"] = [line_text(v) for v in r.get("whole_vision",[])]
        cell["whole_readings"] += [optical(v) for v in r.get("whole_optical",[])]
        if value:
            cell.update(supported=True,literal=value,box=r["box"],figure_verified=True)
    return cells
