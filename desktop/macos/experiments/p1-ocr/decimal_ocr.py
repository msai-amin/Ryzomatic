"""Recognize measured numeric blocks without access to expected values or crops."""

import hashlib
import json
import re
from concurrent.futures import ThreadPoolExecutor

import cv2
import numpy as np
from PIL import Image, ImageOps

from artifacts import ROOT
from native_cells import optical
from neighbor_bands import single_line
from raster_review import line_text, vision
from scientific_grid import inkmap, reconstruct
from verify_cells import read_cell


def number(text):
    if text and re.fullmatch(r"(?:[0-9]+|[0-9]*\. *[0-9]+)", text):
        return text.replace(" ", "")


def interpreted(observation, retry, point):
    primary = line_text(observation)
    value = number(primary)
    if value or not primary or not point or point[0] != 0:
        return value
    # A comma/bullet is not a dot. Require an actual period in a tighter
    # independent crop, identical digits and a compact baseline component.
    suspect = re.fullmatch(r"[,\u2022] *([0-9]+)",primary)
    if suspect:
        alternate = number(line_text(retry))
        if alternate == "."+suspect[1]:
            return alternate


def dot(ink):
    h, width = ink.shape
    parts = cv2.connectedComponentsWithStats(ink)[2][1:].tolist()
    candidates = [(x,x+w) for x,y,w,d,area in parts
                  if .08*h < w < .35*h and .08*h < d < .35*h and .6*h <= y
                  and y+d >= .85*h and .6 < w/d < 1.6 and area >= .5*w*d]
    if len(candidates) == 1:
        left, right = candidates[0]
        if right < width and not ink[:round(.55*h),left:right].any():
            return left, right


def separator(gray, ink):
    point = dot(ink)
    if point:
        return point
    # Faint bleed can attach the dot to a digit. Recover only a stable
    # component at both contrast cuts, not a mark inferred from the text.
    low, high = np.percentile(gray, [5, 95])
    if high-low < 60:
        return None
    a,b = [dot((gray < low+(high-low)*ratio).astype(np.uint8)) for ratio in (.4,.5)]
    if a and b and max(abs(n-m) for n,m in zip(a,b)) <= 1:
        return b


def crop(edges, j, mark, pad):
    x,y,r,b = mark
    return [max(edges[j]+3, x-2*pad), y-pad, min(edges[j+1]-3, r+2*pad), b+pad]


def confirm(value, mark, observations):
    if not value or not observations:
        return False
    if "." in value:
        if not mark:
            return False
        prefix, fraction = value.split(".")
        if bool(prefix) != bool(mark[0]):
            return False
        expected = [prefix, fraction] if prefix else [fraction]
    else:
        if mark:
            return False
        expected = [value]
    if len(expected) != len(observations):
        return False
    for text, reads in zip(expected, observations):
        votes = [optical(r) for r in reads if optical(r)]
        if not votes or any(word != text for word in votes):
            return False
    return True


def digits(image):
    normalized = ImageOps.autocontrast(image, cutoff=1)
    reads = [read_cell(normalized)]
    if not optical(reads[0]):
        reads.append(single_line(normalized))
    return reads


def recognize(path, detector=reconstruct):
    image = Image.open(path).convert("L")
    ink = inkmap(image)
    grids = list(detector(image))
    cells = []
    for g, grid in enumerate(grids):
        for i, row in enumerate(grid["rows"]):
            for j, mark in enumerate(row):
                if not mark:
                    continue
                rect = crop(grid["edges"], j, mark, 3)
                if rect[1] < 0 or rect[3] > image.height:
                    continue
                cells.append(dict(grid=g, row=i, column=j, box=mark, rect=rect))

    readings = vision(path, [c["rect"] for c in cells])
    retries = []
    for cell, observation in zip(cells, readings, strict=True):
        cell["vision"] = observation
        if not number(line_text(observation)):
            retries.append(cell)
    boxes = [crop(grids[c["grid"]]["edges"],c["column"],c["box"],1) for c in retries]
    for cell, retry in zip(retries, vision(path,boxes), strict=True):
        cell["retry"] = retry

    def verify(c):
        x,y,r,b = c["box"]
        point = separator(np.asarray(image.crop((x,y,r,b))), ink[y:b,x:r])
        c["dot"] = point
        c["literal"] = interpreted(c["vision"], c.get("retry"), point)
        c["supported"] = False
        if not c["literal"]:
            return
        ranges = [(x,r)]
        if point:
            left, right = point
            ranges = ([(x,x+left)] if left else []) + [(x+right,r)]
        reads = [digits(image.crop((a,y,z,b))) for a,z in ranges]
        c["digits"] = reads
        c["supported"] = confirm(c["literal"], point, reads)

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(verify, cells))
    return dict(raster=hashlib.sha256(path.read_bytes()).hexdigest(), grids=grids, cells=cells, review_only=True)


if __name__ == "__main__":
    directory = ROOT/"physical/.build/930/p1-eval/input/natural"
    out = ROOT/"numeric"
    out.mkdir(exist_ok=True)
    for path in sorted(directory.glob("*.pdf.png")):
        result = recognize(path)
        print(path.stem, len(result["grids"]), "blocks", sum(c["supported"] for c in result["cells"]),
              "supported of",len(result["cells"]),flush=True)
        (out/(path.stem+".json")).write_text(json.dumps(result,indent=2,allow_nan=False)+"\n")
