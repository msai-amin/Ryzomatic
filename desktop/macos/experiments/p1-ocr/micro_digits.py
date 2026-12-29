"""Pixel-only retries for coarse, touching tabular digits."""

from concurrent.futures import ThreadPoolExecutor

import cv2
import numpy as np
from PIL import Image

from decimal_ocr import confirm, number
from native_cells import optical
from neighbor_bands import single_line
from raster_review import line_text
from scan_restore import batch, eligible, proposal


def spaced(group):
    # Estimate tabular pitch from the observed height. Do not use the
    # expected value or even the OCR string length to select the cuts.
    h,w = group.shape
    ink = np.flatnonzero((group < np.mean(group)).any(axis=0))
    if not len(ink):
        return group
    n = round((ink[-1]-ink[0]+1)/(.625*h))
    if n < 2:
        return group
    pieces = np.split(group, [round(i*w/n) for i in range(1,n)],axis=1)
    gap = np.full((h,round(h*.2)),255,np.uint8)
    out = [pieces[0]]
    for piece in pieces[1:]:
        out.extend([gap,piece])
    return np.hstack(out)


def render(gray, width, sigma, kernel):
    h,w = gray.shape
    scaled = cv2.resize(gray,(round(48*w*width/h),48),interpolation=cv2.INTER_CUBIC)
    padded = np.pad(scaled,12,constant_values=255)
    smooth = cv2.GaussianBlur(padded,(0,0),sigma*48)
    if kernel > 1:
        smooth = cv2.dilate(smooth,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(kernel,kernel)))
    return cv2.normalize(smooth,None,0,255,cv2.NORM_MINMAX)


def candidates(gray, cells):
    for i,cell in enumerate(cells):
        x,y,r,b = cell["box"]
        if b-y > 22:
            continue
        point = eligible(cell,gray)
        if point:
            yield i,list(point),gray[y:b,x:r]


def conflicts(value, groups):
    if not groups:
        return False
    parts = value.split(".")
    return len(groups) != len(parts) or any(
        optical(read) not in (None,part)
        for part,reads in zip(parts,groups,strict=True) for read in reads
    )


def corroborate(cell, observations, prior):
    value = proposal(cell,observations)
    if not value or not prior:
        return value
    # No voting away a conflicting supported reading from the first retry.
    for obs in prior["vision"]:
        text = line_text(obs)
        if text and (number(text) not in (None,value) or any(s in text for s in ",+-%\u2212")):
            return None
    if conflicts(value,prior["digits"]):
        return None
    return value


def retry(gray, cells, earlier, evidence=None):
    previous = {entry["index"]:entry for entry in earlier}
    pending = list(candidates(gray,cells))
    inference = evidence is None
    if inference:
        tiles = [render(g,*setting) for _,_,g in pending
                 for setting in ((1.1,.05,3),(1,.07,5))]
        reads = list(batch(tiles))
        evidence = [dict(index=i,point=p,vision=[a,b])
                    for (i,p,_),a,b in zip(pending,reads[::2],reads[1::2],strict=True)]
    result = [dict(c) for c in cells]

    def check(pair):
        (i,point,g), item = pair
        if item["index"] != i or item["point"] != point or len(item["vision"]) != 2:
            raise ValueError("Changed pixel retry")
        value = corroborate(cells[i],item["vision"],previous.get(i))
        if inference:
            item["digits"] = []
            if value:
                for group in (g[:,:point[0]],g[:,point[1]:]):
                    band = spaced(group)
                    item["digits"].append([single_line(Image.fromarray(render(band,*setting)))
                                           for setting in ((1,.04,1),(1,.07,5),(.9,.05,3))])
        digits = item["digits"]
        if [len(v) for v in digits] != ([3,3] if value else []):
            raise ValueError("Incomplete spaced digit readings")
        accepted = value if (confirm(value,point,digits)
                             and not conflicts(value,cells[i].get("digits"))) else None
        if inference:
            item["value"] = accepted
        elif item["value"] != accepted:
            raise ValueError("Unsupported pixel reading")
        if accepted:
            result[i].update(literal=accepted,supported=True,spaced=True)

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(check,zip(pending,evidence,strict=True)))
    return result,evidence
