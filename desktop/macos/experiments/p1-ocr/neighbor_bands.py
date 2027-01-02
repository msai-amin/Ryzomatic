"""Image-only adjacency proposals, independent of the earlier grid indices."""

import csv
import io
import json
import os
import subprocess
import sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from itertools import combinations

import cv2
import numpy as np
from PIL import Image, ImageOps

from artifacts import ROOT, evidence, load_page
from display_structure import runs
from native_cells import optical
from raster_review import line_text, vision
from stage_rasters import independent


def pixels(image):
    ink = (np.asarray(image) < 180).astype(np.uint8)
    # Treat extended rules as separators, never as OCR characters.
    h = cv2.morphologyEx(ink, cv2.MORPH_OPEN, np.ones((1, 76), np.uint8))
    v = cv2.morphologyEx(ink, cv2.MORPH_OPEN, np.ones((76, 1), np.uint8))
    return ink & ~(h | v), h, v


def measure(layers, box):
    ink, h, v = layers
    x, y, r, b = map(round, box)
    height = b-y
    if height < 8 or r-x < 5:
        return None
    pad = round(.2*height)
    l, t = max(0, x-pad), max(0, y-pad)
    crop = ink[t:b+pad, l:r+pad]
    count, _, stats, _ = cv2.connectedComponentsWithStats(crop)
    parts = []
    for left, top, width, depth, area in stats[1:count].tolist():
        a, z = l+left, t+top
        if area >= 3 and x <= a+width/2 < r and y <= z+depth/2 < b:
            parts.append((a, z, a+width, z+depth))
    if not parts:
        return None
    a, z, c, d = [op(p[k] for p in parts) for k, op in enumerate((min,min,max,max))]
    if (d-z < .32*height or d-z > 1.2*height or c-a < min(.25*(r-x),.22*(d-z))
            or v[z:d,a:c].any() or h[z:d,a:c].any()):
        return None
    if any(ink[z:d, max(0, x0):x1].any() for x0,x1 in ((a-2,a),(c,c+2))):
        return None
    return [a,z,c,d]


def padded(layers, mark, pad):
    ink, h, v = layers
    occupied = ink | h | v
    x,y,r,b = mark
    for _ in range(pad):
        if x > 0 and not occupied[y:b,x-1].any():
            x -= 1
        if r < ink.shape[1] and not occupied[y:b,r].any():
            r += 1
        if y > 0 and not occupied[y-1,x:r].any():
            y -= 1
        if b < ink.shape[0] and not occupied[b,x:r].any():
            b += 1
    return [x,y,r,b]


def corridor(layers, first, second, horizontal):
    ink, h, v = layers
    if not horizontal:
        return corridor((ink.T,v.T,h.T), [first[i] for i in (1,0,3,2)], [second[i] for i in (1,0,3,2)], True)
    x,y,r,b = first
    a,t,c,d = second
    if a <= r or min(b,d)-max(t,y) < .55*min(b-y,d-t):
        return False
    top, bottom = max(t,y),min(b,d)
    if a-r > 14*max(b-y,d-t) or ink[top:bottom,r:a].sum() > 2:
        return False
    rules = runs(v[top:bottom,r:a].any(0))
    if len(rules) > 1 and (len(rules) != 2 or rules[1][0]-rules[0][1] > 8):
        return False
    return True


def single_line(image, *, border=14):
    buffer = io.BytesIO()
    ImageOps.expand(image, border=border, fill=255).save(buffer, format="PNG")
    result = subprocess.run(["tesseract", "stdin", "stdout", "-l", "eng", "--psm", "7", "tsv"],
                            input=buffer.getvalue(), capture_output=True, timeout=15, check=True,
                            env={**os.environ, "OMP_THREAD_LIMIT": "1"})
    rows = csv.DictReader(io.StringIO(result.stdout.decode()), delimiter="\t", quoting=csv.QUOTE_NONE)
    return [(row["text"], float(row["conf"])) for row in rows if row["level"] == "5" and row["text"]]


def check_text(literal, local, readings):
    votes = [optical(row) for row in readings if optical(row)]
    return bool(votes and all(v == literal for v in votes)
                and (local == literal or (not local and len(votes) >= 2)))


def propose(path, tokens):
    scan, key = load_page(path)
    evidence(scan, [[tokens]], True)
    first = Image.open(path.with_suffix(".png")).convert("L")
    other = independent(path, key)
    if other.size != tuple(2*x for x in first.size):
        raise ValueError("Changed independent raster")
    layout = pixels(first)
    alternate = pixels(other.resize(first.size, Image.Resampling.LANCZOS))
    candidates = []
    for token in tokens:
        a,b = [measure(scene,token["box"]) for scene in (layout,alternate)]
        if not a or not b or max(abs(u-v) for u,v in zip(a,b)) > 3:
            continue
        box = padded(layout, a, 4 if a[2]-a[0] < 12 else 6)
        candidates.append(dict(token=token, mark=a, other=b, rect=box))
    # Very small glyphs need the higher-resolution raster. The scale
    # decision depends only on ink height, never the recognized value.
    for small in (True, False):
        batch = [q for q in candidates if (q["mark"][3]-q["mark"][1] < 17) == small]
        image = path.with_suffix(".png")
        if small:
            image = ROOT/"raster-only"/image.name
        observed = vision(image, [[v*(2 if small else 1) for v in q["rect"]] for q in batch])
        for entry, result in zip(batch, observed, strict=True):
            entry["vision"] = result

    def verify(entry):
        result = entry["vision"]
        literal = entry["token"]["text"]
        entry["supported"] = False
        if line_text(result) not in (None,literal):
            return
        rect = padded(alternate,entry["other"],4)
        reads = [single_line(first.crop(padded(layout,entry["mark"],4))),
                 single_line(other.crop([v*2 for v in rect]))]
        if not any(optical(r) for r in reads):
            tight = other.crop([v*2 for v in padded(alternate,entry["other"],2)])
            reads.append(single_line(tight.resize((round(tight.width*28/tight.height),28),Image.Resampling.LANCZOS)))
        entry["independent"] = reads
        entry["supported"] = check_text(literal,line_text(result),reads)

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(verify,candidates))

    edges = links(candidates, layout, alternate)
    return dict(fingerprint=key, digest=scan["digest"], candidates=candidates, edges=edges)


def links(candidates, layout, alternate):
    # Only consider immediate optical neighbors with a clear corridor on
    # both renders. A nearer proposal vetoes a link even if OCR rejected it.
    possible = defaultdict(list)
    for i,j in combinations(range(len(candidates)),2):
        for s,t in ((i,j),(j,i)):
            a,b = candidates[s],candidates[t]
            for direction in ("right","down"):
                if all(corridor(scene,a[k],b[k],direction=="right") for scene,k in
                       ((layout,"mark"),(alternate,"other"))):
                    possible[s,direction].append(t)
                    possible[t,{"right":"left","down":"up"}[direction]].append(s)
    edges = []
    reverse = {"right":"left","down":"up"}
    for (s,d),ends in list(possible.items()):
        if d not in reverse or len(ends)!=1 or possible[ends[0],reverse[d]] != [s]:
            continue
        t = ends[0]
        if (candidates[s]["supported"] and candidates[t]["supported"]
                and candidates[s]["token"]["start"] != candidates[t]["token"]["start"]):
            edges.append([s,d,t])
    return edges


def main():
    from context_cells import process

    broad = "--all-tables" in sys.argv
    output = ROOT/("neighbors-all" if broad else "neighbors")
    output.mkdir(exist_ok=True)
    for raster in sorted((ROOT/"raster-only").glob("*.pdf.png")):
        pdf = "tables/"+raster.stem
        path = ROOT/"input"/(pdf+".json")
        if not path.exists():
            continue
        if broad:
            pred = json.loads((ROOT/"predictions"/(pdf+".json")).read_bytes())
            grids = [g for g in pred["grids"] if g]
        else:
            grids = [t["original"]["proposal"] for t in process(pdf,replay=True)]
        outputs = []
        for grid in grids:
            tokens = [t for row in grid for t in row if t]
            outputs.append(propose(path,tokens))
        print(pdf[7:15], sum(len(t["edges"]) for t in outputs),flush=True)
        (output/path.name).write_text(json.dumps(outputs,indent=2,allow_nan=False)+"\n")


if __name__ == "__main__":
    main()
