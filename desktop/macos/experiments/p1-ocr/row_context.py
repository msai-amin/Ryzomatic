"""Collect and replay source evidence for open tables. No audit labels or indexing."""

import json
import re
from collections import Counter

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from context_cells import process
from formula_net import session
from independent_cells import agrees, read, render
from open_layout import consensus, geometry, tracks
from ruled_headers import words_in
from verify_cells import inside


def leader(image, rect, scale):
    """Locate a repeated, baseline-aligned run of dots following the last glyph."""
    ink = np.asarray(image.crop(tuple(scale*c for c in rect))) < 165
    stats = cv2.connectedComponentsWithStats(ink.astype(np.uint8))[2][1:]
    dots = []
    for x, y, w, h, area in sorted(stats, key=lambda s: -s[0]):
        if area < 2:
            continue
        if y >= .56*len(ink) and 1 <= w <= 4*scale and 1 <= h <= 4*scale:
            dots.append((int(x), int(y)))
            continue
        if len(dots) < 2 or h < .3*len(ink):
            return None
        if (np.ptp([v for _, v in dots]) > scale or
                any(not 3*scale <= a-c <= 9*scale for (a, _), (c, _) in zip(dots, dots[1:]))):
            return None
        gap = dots[-1][0]-int(x+w)
        if gap < 2*scale:
            return None
        return len(dots), rect[0]+round((dots[-1][0]-gap/2)/scale)
    return None


def label_region(primary, alternate, rect, tokens):
    # A leader is layout, not evidence of a word's spelling. Keep the exact
    # Vision token and separately record its verified UTF-16 prefix.
    words = [t["text"] for t in tokens]
    ranges = [[t["start"], t["end"]] for t in tokens]
    left = leader(primary, rect, 1)
    right = leader(alternate, rect, 2)
    if left and right and left[0] == right[0] and abs(left[1]-right[1]) <= 1 and words:
        match = re.fullmatch(r"([A-Za-z]+)(\.{2,})", words[-1])
        if match:
            words[-1] = match[1]
            ranges[-1][1] -= len(match[2])
            rect = [rect[0], rect[1], right[1], rect[3]]
    return words, ranges, rect


def row_paths(labels):
    # Never borrow a label across an unresolved parent or duplicate sibling.
    names = {entry["row"]: entry["label"] for entry in labels if entry["row"] == entry["parent"]}
    counts = Counter(names.values())
    siblings = Counter((entry["parent"], entry["label"]) for entry in labels
                       if entry["parent"] != entry["row"])
    paths = []
    for entry in labels:
        parent, row, leaf = entry["parent"], entry["row"], entry["label"]
        title = names.get(parent)
        if (parent != row and title and leaf and counts[title] == 1
                and siblings[parent, leaf] == 1 and title != leaf):
            paths.append(dict(row=row, parent=parent, path=[title, leaf]))
    return paths


def measure(page, grid, src, alt, shape, saved=None, *, allow_pair=False):
    original = np.asarray(src) < 165
    other = np.asarray(alt.resize(src.size, Image.Resampling.LANCZOS)) < 165
    cells, groups, marks = consensus(shape, original, other, allow_pair)
    labels, positions = [], []
    for (parent, row), rect in groups.items():
        tokens = words_in(page, rect)
        words, ranges, crop = label_region(src, alt, rect, tokens)
        reading = read(alt, crop, 0) if saved is None else saved["labels"][len(labels)]["reading"]
        valid = (words and all(re.fullmatch(r"[^\W\d_]+\.?", w) for w in words)
                 and agrees([dict(text=w) for w in words], reading))
        labels.append(dict(parent=parent+1, row=row+1, rect=rect, tokens=tokens, ranges=ranges,
                           crop=crop, reading=reading, label=" ".join(words) if valid else None))
    for (i, j), rect in cells.items():
        token = grid[i][j]
        if not token:
            continue
        reading = read(alt, rect, 0) if saved is None else saved["positions"][len(positions)]["reading"]
        unique = words_in(page, rect) == [token]
        aligned = all(inside({"box": box}, token["box"]) for box in marks[i, j])
        # Preserve the full word, sign and units. Do not normalize ranges,
        # approximate matches or let fragments count as complete values.
        supported = unique and aligned and agrees([token], reading) and bool(
            re.fullmatch(r"(?:[A-Za-z]+|[+-]?[0-9]+(?:\.[0-9]+)?)", token["text"]))
        positions.append(dict(row=i+1, column=j+1, rect=rect, token=token, reading=reading,
                              unique=unique, ink_bounds=marks[i, j], aligned=aligned, supported=supported))
    return dict(shape=shape, proposal=grid, labels=labels, paths=row_paths(labels), positions=positions)


def without_rules(image, shape, size, scale):
    # Stress test only. Keep the source immutable and remove separators
    # separately on each raster, refusing any band that could erase text.
    copy = image.copy()

    def layout():
        sample = copy if scale == 1 else copy.resize(size, Image.Resampling.LANCZOS)
        return tracks(np.asarray(sample) < 165, shape)

    before = layout()
    for a, b in before["rules"]:
        if any(t < b+3 and end > a-3 for t, end in before["lines"]):
            raise ValueError("Rule removal would touch a text track")
        copy.paste(255, (0, (a-3)*scale, copy.width, (b+3)*scale))
    after = layout()
    if not after or after["rules"] or after["vertical"] or after["lines"] != before["lines"]:
        raise ValueError("Cannot isolate rule-free geometry")
    return copy, [list(rule) for rule in before["rules"]]


def borderless_check(page, grid, primary, alt, outcome, record):
    shape = outcome["shape"]
    first, rules = without_rules(primary, shape, primary.size, 1)
    second, other = without_rules(alt, shape, primary.size, 2)
    saved = record["borderless"] if record else None
    trial = measure(page, grid, first, second, shape, saved)
    for a, b in zip(outcome["positions"], trial["positions"], strict=True):
        if any(a[k] != b[k] for k in ("row", "column", "token", "supported")):
            raise ValueError("Unstable placement after rule removal")
    return dict(removed=[rules, other], positions=trial["positions"])


def analyze(pdf, model=None):
    path = ROOT/"input"/(pdf+".json")
    page, key = load_page(path)
    pred = json.loads((ROOT/"predictions"/(pdf+".json")).read_bytes())
    tables = process(pdf, replay=True)
    dest = ROOT/"row-context"/path.name
    saved = json.loads(dest.read_bytes()) if model is None else None
    result = dict(fingerprint=key, digest=page["digest"], tables=[], review_only=True)
    if tables:
        image = Image.open(path.with_suffix(".png")).convert("RGB")
        primary = image.convert("L")
        alt = render(pdf, image.size)
        for index, table in enumerate(tables):
            grid = table["original"]["proposal"]
            bounds = pred["detections"][pred["grids"].index(grid)]
            record = saved["tables"][index] if saved is not None else None
            shape = record["shape"] if record else geometry(model, image, page, bounds, grid)
            if len(shape["cols"]) != len(grid[0]) or len(shape["rows"]) != len(grid):
                raise ValueError(f"Dimensions changed: {pdf}")
            outcome = measure(page, grid, primary, alt, shape, record)
            if outcome["positions"]:
                outcome["borderless"] = borderless_check(page, grid, primary, alt, outcome, record)
            result["tables"].append(dict(outcome, bounds=bounds))
    if saved is None:
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(json.dumps(result, allow_nan=False, indent=2)+"\n")
    elif saved != result:
        raise ValueError(f"Stale row or placement evidence: {pdf}")
    return result["tables"]


if __name__ == "__main__":
    model = session("structure/onnx/model.onnx")
    inputs = sorted((ROOT/"input"/"tables").glob("*.pdf.json"))
    if not inputs:
        raise ValueError("Missing frozen inputs")
    for path in inputs:
        for t in analyze("tables/"+path.stem, model):
            print(path.stem, len(t["paths"]), sum(c["supported"] for c in t["positions"]), flush=True)
