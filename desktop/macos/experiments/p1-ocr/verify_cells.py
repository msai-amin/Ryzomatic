"""Pixel corroboration for fallback tables only. No benchmark or review labels."""

import argparse
import csv
import hashlib
import io
import json
import os
import re
import subprocess
from collections import Counter

import numpy as np
from PIL import Image, ImageOps

from artifacts import ROOT, evidence, load_page
from fallback import additions


def boundaries(profile, start, end, count):
    # Coalesce double rules. Outside rules are optional, but every internal
    # boundary must be visible independently of the predicted word positions.
    points = np.flatnonzero(profile >= .5)
    if not len(points):
        return None
    rules = [int(group.mean()) for group in np.split(points, np.where(np.diff(points) > 8)[0]+1)]
    margin = min(12, (end-start)/count*.2)
    inside = [p for p in rules if start+margin < p < end-margin]
    if len(inside) != count-1:
        return None
    reach = (end-start)/count*.6
    first = max((p for p in rules if start-reach <= p <= start+margin), default=start)
    last = min((p for p in rules if end-margin <= p <= end+reach), default=end)
    edges = [first, *inside, last]
    return edges if min(np.diff(edges)) >= 14 else None


def read_cell(image):
    # No whitelist, OCR hint or candidate text is passed to the second engine.
    buffer = io.BytesIO()
    padded = ImageOps.expand(image, border=8, fill=255)
    padded.resize((2*padded.width, 2*padded.height), Image.Resampling.LANCZOS).save(buffer, format="PNG")
    result = subprocess.run(
        ["tesseract", "stdin", "stdout", "-l", "eng", "--psm", "6", "tsv"],
        input=buffer.getvalue(), capture_output=True, check=True, timeout=15,
        env={**os.environ, "OMP_THREAD_LIMIT": "1"},
    )
    rows = csv.DictReader(io.StringIO(result.stdout.decode()), delimiter="\t", quoting=csv.QUOTE_NONE)
    return [(r["text"], float(r["conf"])) for r in rows if r["level"] == "5" and r["text"]]


def inside(token, rect):
    x, y, right, bottom = rect
    a, b, c, d = token["box"]
    overlap = max(0, min(c, right)-max(a, x)) * max(0, min(d, bottom)-max(b, y))
    return a < c and b < d and overlap >= .8*(c-a)*(d-b)


def verify_cell(image, token, rect):
    x, y, right, bottom = rect
    if not inside(token, rect):
        return {"reason": "position"}
    words = read_cell(image.crop((x+3, y+3, right-3, bottom-3)))
    if len(words) != 1 or words[0][0] != token["text"]:
        return {"reason": "disagreement", "words": words}
    if not words[0][1] >= 80:
        return {"reason": "confidence", "words": words}
    return {"reason": "corroborated", "words": words}


def ruled_layout(image, bounds, grid):
    x, y, right, bottom = bounds
    ink = np.asarray(image) < 165
    cols = boundaries(ink[y:bottom, :].mean(axis=0), x, right, len(grid[0]))
    rows = boundaries(ink[:, x:right].mean(axis=1), y, bottom, len(grid))
    if cols and rows and all(any(row) for row in grid) and all(any(col) for col in zip(*grid, strict=True)):
        return cols, rows
    return None


def verify_grid(image, bounds, grid):
    layout = ruled_layout(image, bounds, grid)
    checks = []
    for r, row in enumerate(grid):
        line = []
        for c, token in enumerate(row):
            if not token:
                line.append(None)
            elif not layout:
                line.append({"reason": "layout"})
            else:
                cols, rows = layout
                rect = (cols[c], rows[r], cols[c+1], rows[r+1])
                line.append(dict(verify_cell(image, token, rect), box=rect))
        checks.append(line)
    return checks


def verified_grid(grid, checks):
    def verified_token(token, check):
        if not token or not check or check["reason"] != "corroborated":
            return None
        words = check["words"]
        if len(words) != 1 or words[0][0] != token["text"] or not 80 <= words[0][1] <= 100:
            raise ValueError("Inconsistent second OCR reading")
        return token

    return [[verified_token(t, check) for t, check in zip(row, line, strict=True)]
            for row, line in zip(grid, checks, strict=True)]


def for_index(grid, checks):
    return mask_values(grid, verified_grid(grid, checks))


def mask_values(grid, verified):
    # Never collapse missing positions. Require both independently
    # corroborated, unambiguous axes, including for multiline labels.
    def label(token):
        if token.get("parts"):
            words = [t["text"] for t in token["parts"]]
            return 2 <= len(words) <= 4 and all(w.isalpha() for w in words) and token["text"] == " ".join(words)
        return token["text"].isalpha()

    headers = Counter(t["text"] for t in grid[0][1:] if t)
    labels = Counter(row[0]["text"] for row in grid[1:] if row[0])
    masked = [[None for _ in row] for row in grid]
    for r, row in enumerate(verified[1:], 1):
        if not row[0] or labels[row[0]["text"]] != 1 or not label(row[0]):
            continue
        for c, cell in enumerate(row[1:], 1):
            title = verified[0][c]
            if (not title or headers[title["text"]] != 1 or not label(title)
                    or not cell or not re.fullmatch(r"[+-]?[0-9]+(?:\.[0-9]+)?", cell["text"])):
                continue
            masked[r][0], masked[0][c], masked[r][c] = row[0], title, cell
    return masked


def checked_tables(pdf, key, digest, proposals):
    result = json.loads((ROOT / "checked" / (pdf+".json")).read_bytes())
    predictions = (ROOT / "predictions" / (pdf+".json")).read_bytes()
    if (result["fingerprint"] != key or result["digest"] != digest or not result["review_only"]
            or result["predictions"] != hashlib.sha256(predictions).hexdigest()):
        raise ValueError(f"Changed table source: {pdf}")
    for grid, record in zip(proposals, result["tables"], strict=True):
        if grid != record["proposal"] or record["masked"] != for_index(grid, record["checks"]):
            raise ValueError(f"Changed table decision: {pdf}")
    return result["tables"]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    target = ROOT / "checked" / "tables"
    target.mkdir(parents=True, exist_ok=True)
    paths = sorted((ROOT / "input" / "tables").glob("*.pdf.json"))
    if not paths:
        raise ValueError("Missing input tables")
    counts = Counter()
    for path in paths:
        page, key = load_page(path)
        base = json.loads(path.with_suffix(".native").read_bytes())
        prediction = (ROOT / "predictions" / "tables" / path.name).read_bytes()
        pred = json.loads(prediction)
        if key != pred["fingerprint"] or any(p["digest"] != page["digest"] for p in (base, pred)):
            raise ValueError(f"Stale tables: {path}")
        proposals = additions(base["grids"], pred["grids"], pred["detections"])
        if args.only_new and (target / path.name).exists():
            checked_tables("tables/" + path.stem, key, page["digest"], proposals)
            continue
        tables = []
        for grid in proposals:
            evidence(page, [grid], True)
            box = pred["detections"][pred["grids"].index(grid)]
            image = Image.open(path.with_suffix(".png")).convert("L")
            checks = verify_grid(image, box, grid)
            counts.update(t["reason"] for row in checks for t in row if t)
            tables.append(dict(proposal=grid, checks=checks, masked=for_index(grid, checks)))
        report = dict(fingerprint=key, digest=page["digest"], predictions=hashlib.sha256(prediction).hexdigest(),
                      tables=tables, review_only=True)
        (target / path.name).write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(len(paths), "pages", counts)


if __name__ == "__main__":
    main()
