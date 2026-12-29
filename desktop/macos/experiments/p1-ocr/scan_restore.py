"""Review-only scan retries. Only page pixels and the original OCR trial enter here."""

import hashlib
import re
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from decimal_ocr import confirm, number
from neighbor_bands import single_line
from raster_review import line_text, vision


def flatten(gray):
    # Estimate paper locally, but apply the same gain to every residual.
    # Per-tile gains can turn tiny fluctuations in blank cells into ink.
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (35, 35))
    paper = cv2.morphologyEx(gray, cv2.MORPH_CLOSE, kernel)
    density = cv2.subtract(paper, gray)
    depth = np.percentile(density, 99.5)
    if depth < 16:
        return None
    return 255 - cv2.convertScaleAbs(density, alpha=min(6, 255/depth))


def point_at(ink):
    # Diagonally adjacent pixels can be separate in a coarse binary scan.
    # Do not cut through an actual stroke, even if the OCR predicts a point.
    h, w = ink.shape
    parts = cv2.connectedComponentsWithStats(ink, connectivity=4)[2][1:].tolist()
    marks = [(x,x+width) for x,y,width,height,area in parts
             if .09*h <= width <= .34*h and .09*h <= height <= .34*h
             and .4 <= width/height <= 2.5 and area >= .6*width*height
             and y >= .62*h and y+height >= .82*h
             and x >= .3*h and w-x-width >= .3*h
             and not ink[:y, x:x+width].any()]
    if len(marks) != 1:
        return None
    left,right = marks[0]
    for group in (ink[:,:left], ink[:,right:]):
        occupied = np.flatnonzero(group.any(axis=1))
        if len(occupied) < .65*h or occupied[-1]+1 < .8*h:
            return None
    return marks[0]


def raw_point(gray):
    low, high = np.percentile(gray, [5, 95])
    if high-low < 32:
        return None
    a,b = (point_at((gray < low+(high-low)*f).astype(np.uint8)) for f in (.4,.5))
    if a and b and max(abs(i-j) for i,j in zip(a,b)) <= 1:
        return b


def views(gray, intermediate=False):
    h,w = gray.shape
    enlarged = cv2.resize(gray, (round(48*w/h),48), interpolation=cv2.INTER_CUBIC)
    padded = np.pad(enlarged, 12, constant_values=int(gray.max()))
    smooth = cv2.GaussianBlur(padded, (0,0), .04*48)
    # Ease ink spread in the alternate view only. Neither view can supply
    # the punctuation position, which must be measured before restoration.
    bold = cv2.GaussianBlur(padded, (0,0), .055*48)
    thinned = cv2.dilate(bold, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5,5)))
    variants = [smooth, thinned]
    if intermediate:
        medium = cv2.GaussianBlur(padded, (0,0), .05*48)
        variants.append(cv2.dilate(medium, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3,3))))
    return [cv2.normalize(view, None, 0, 255, cv2.NORM_MINMAX) for view in variants]


def batch(tiles):
    # One Vision process per bounded sheet, with a separate ROI per view.
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory)/"views.png"
        for pos in range(0,len(tiles),64):
            group = tiles[pos:pos+64]
            sheet = np.full((82*len(group),max(a.shape[1] for a in group)),255,np.uint8)
            rects = []
            for i, tile in enumerate(group):
                h,w = tile.shape
                sheet[i*82:i*82+h,:w] = tile
                rects.append([0,i*82,w,i*82+h])
            Image.fromarray(sheet).save(path)
            yield from vision(path,rects)


def proposal(cell, readings):
    if len(readings) != 2:
        return None
    a,b = (number(line_text(obs)) for obs in readings)
    if not a or a != b or "." not in a or a.startswith("."):
        return None
    for original in (cell["vision"], cell.get("retry")):
        text = line_text(original)
        # A sign, unit, comma, or competing complete value is a veto. A
        # truncated decimal prefix may corroborate, but never supply digits.
        if text and not (number(text) == a or
                         (re.fullmatch(r"[0-9]+\.", text) and a.startswith(text))):
            return None
    return a


def eligible(cell, pixels):
    if cell["supported"]:
        return None
    x,y,r,b = cell["box"]
    if 10 <= b-y <= 36 and r-x <= 9*(b-y):
        return raw_point(pixels[y:b,x:r])


def retries(png, trial):
    if hashlib.sha256(png.read_bytes()).hexdigest() != trial["raster"]:
        raise ValueError("Changed scan")
    gray = np.asarray(Image.open(png).convert("L"))
    tiles, attempts = [], []
    for index, cell in enumerate(trial["cells"]):
        point = eligible(cell,gray)
        if point:
            x,y,r,b = cell["box"]
            tiles.extend(views(gray[y:b,x:r]))
            attempts.append(dict(index=index, point=list(point)))

    def verify(attempt):
        cell = trial["cells"][attempt["index"]]
        value = proposal(cell,attempt["vision"])
        attempt["digits"] = []
        if value:
            x,y,r,b = cell["box"]
            a,z = attempt["point"]
            for start, end in ((x,x+a),(x+z,r)):
                region = gray[y:b,start:end]
                reads = [single_line(Image.fromarray(view)) for view in views(region, intermediate=True)]
                attempt["digits"].append(reads)
        attempt["value"] = value if confirm(value, attempt["point"], attempt["digits"]) else None

    readings = list(batch(tiles))
    for attempt, a, b in zip(attempts, readings[::2], readings[1::2], strict=True):
        attempt["vision"] = [a,b]
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(verify, attempts))
    return attempts


def replay(gray, trial, attempts):
    cells = [dict(c) for c in trial["cells"]]
    expected = ((i, p) for i,c in enumerate(cells) if (p := eligible(c,gray)))
    for (index, point), evidence in zip(expected, attempts, strict=True):
        if index != evidence["index"] or list(point) != evidence["point"]:
            raise ValueError("Changed decimal location")
        cell = cells[index]
        value = proposal(cell, evidence["vision"])
        digits = evidence["digits"]
        if (value and [len(group) for group in digits] != [3,3]) or (not value and digits):
            raise ValueError("Incomplete digit evidence")
        verified = value if confirm(value, point, digits) else None
        if verified != evidence["value"]:
            raise ValueError("Unsupported retry")
        if verified:
            cell.update(literal=verified, supported=True, restored=True)
    return cells
