"""Blind source reread. This module cannot see audit judgments or reference answers."""

import io
import json
import math
import subprocess

import numpy as np
from PIL import Image

from artifacts import ROOT, evidence, load_page
from context_cells import process
from ruled_headers import lattice, line, local_span, words_in
from verify_cells import inside, read_cell


def render(pdf, size):
    # Read the original PDF with a renderer independent of PDFKit. Reproduce
    # the export's crop box at twice the source resolution for small print.
    result = subprocess.run([
        "pdftoppm", "-scale-dimension-before-rotation", "-cropbox", "-singlefile",
        "-scale-to-x", str(2*size[0]), "-scale-to-y", str(2*size[1]), "-gray",
        str(ROOT.parent/"independent"/pdf),
    ], capture_output=True, check=True, timeout=90)
    image = Image.open(io.BytesIO(result.stdout)).convert("L")
    if image.size != (2*size[0], 2*size[1]):
        raise ValueError(f"Unexpected Poppler size: {pdf}")
    return image


def read(image, box, pad):
    x, y, r, b = box
    rect = [max(0, math.floor(2*x)-pad), max(0, math.floor(2*y)-pad),
            min(image.width, math.ceil(2*r)+pad), min(image.height, math.ceil(2*b)+pad)]
    if rect[2]-rect[0] < 4 or rect[3]-rect[1] < 4:
        return []
    return read_cell(image.crop(rect))


def agrees(tokens, readings):
    return bool(tokens and [t["text"] for t in tokens] == [w for w, _ in readings]
                and all(80 <= c <= 100 for _, c in readings))


def check_span(image, ink, page, span):
    readings = [read(image, rect, 0) for rect in [span["parent"], *span["children"]]]
    text_agrees = all(agrees(ts, ws) for ts, ws in zip(span["tokens"], readings, strict=True))
    boxes = local_span(ink, span["parent"], span["children"], span["tokens"][0] if text_agrees else ())
    measured = [read(image, rect, -6) for rect in boxes] if boxes else []
    paths = []
    if (text_agrees and boxes and all(words_in(page, rect) == tokens and agrees(tokens, words)
            for rect, tokens, words in zip(boxes, span["tokens"], measured, strict=True))):
        titles = [" ".join(t["text"] for t in tokens) for tokens in span["tokens"]]
        if (all(any(c.isalpha() for c in text) for text in titles)
                and len(set(titles[1:])) == len(titles)-1):
            paths = [[titles[0], leaf] for leaf in titles[1:]]
    return dict(span, readings=readings, text_agrees=text_agrees, measured=measured, boxes=boxes, paths=paths)


def closed_rect(layout, grid, i, j):
    if not layout:
        return None
    ink, cols, rows, left, top = layout
    if len(rows) != len(grid)+1 or len(cols) != len(grid[0])+1:
        return None
    x, r = cols[j:j+2]
    y, b = rows[i:i+2]
    if min(line(ink, x, y, b), line(ink, r, y, b), line(ink.T, y, x, r), line(ink.T, b, x, r)) < .92:
        return None
    return [x+left, y+top, r+left, b+top]


def audit_grid(image, page, bounds, grid):
    evidence(page, [grid], True)
    layout = lattice(image.resize((image.width//2, image.height//2), Image.Resampling.LANCZOS), bounds)
    checks = []
    for i, row in enumerate(grid):
        for j, token in enumerate(row):
            if token is None:
                continue
            literal = read(image, token["box"], 4)
            rect = closed_rect(layout, grid, i, j)
            full = None
            if rect and inside(token, rect) and words_in(page, rect) == [token]:
                full = read(image, rect, -6)
            checks.append(dict(row=i, col=j, literal=literal, rect=rect, full=full))
    return checks


def main():
    dest = ROOT/"independent-cells"
    dest.mkdir(exist_ok=True)
    count = 0
    for path in sorted((ROOT/"input"/"tables").glob("*.pdf.json")):
        pdf = "tables/"+path.stem
        page, key = load_page(path)
        pred = json.loads((ROOT/"predictions"/"tables"/path.name).read_bytes())
        headers = json.loads((ROOT/"header-review"/path.name).read_bytes())
        if (headers["fingerprint"] != key or headers["digest"] != page["digest"]
                or headers["detections"] != pred["detections"]):
            raise ValueError("Stale header detection")
        tables = process(pdf, replay=True)
        if tables or any(headers["proposals"]):
            with Image.open(path.with_suffix(".png")) as exported:
                image = render(pdf, exported.size)
                ink = np.asarray(image.resize(exported.size, Image.Resampling.LANCZOS)) < 165
        checks = []
        for table in tables:
            grid = table["original"]["proposal"]
            box = pred["detections"][pred["grids"].index(grid)]
            cells = audit_grid(image, page, box, grid)
            count += len(cells)
            checks.append(dict(proposal=grid, cells=cells))
        groups = []
        for spans in headers["proposals"]:
            for span in spans:
                groups.append(check_span(image, ink, page, span))
        record = dict(fingerprint=key, digest=page["digest"], tables=checks, spans=groups, review_only=True)
        (dest/path.name).write_text(json.dumps(record, allow_nan=False, indent=2)+"\n")
    print(count, "occupied positions reread")


if __name__ == "__main__":
    main()
