"""Recover missing multiline axis labels, never missing values or cell boundaries."""

import json
from collections import Counter

from PIL import Image

from artifacts import ROOT, evidence, load_page
from fallback import additions
from predict import contains
from verify_cells import checked_tables, inside, mask_values, read_cell, ruled_layout, verified_grid, verify_grid


def axis_parts(page, rect):
    parts = []
    for token in page["tokens"]:
        x, y, right, bottom = token["box"]
        if contains(rect, (x+right)/2, (y+bottom)/2):
            if not inside(token, rect) or not token["text"].isalpha():
                return []
            parts.append(token)
    if not 2 <= len(parts) <= 4:
        return []
    # One word per printed line. Do not sort by page offsets: PDF text
    # order may interleave words from other columns between the lines.
    parts.sort(key=lambda t: t["box"][1])
    for first, second in zip(parts, parts[1:]):
        a, top, b, end = first["box"]
        c, y, d, bottom = second["box"]
        if y-top < .5*min(end-top, bottom-y) or max(a, c) >= min(b, d):
            return []
    evidence(page, [[parts]], True)
    return parts


def axes(page, image, bounds, grid, readings=None):
    layout = ruled_layout(image, bounds, grid)
    if not layout:
        return []
    cols, rows = layout
    found = []
    for i, row in enumerate(grid):
        for j, cell in enumerate(row):
            if cell or (i == 0) == (j == 0):
                continue
            rect = [cols[j], rows[i], cols[j+1], rows[i+1]]
            parts = axis_parts(page, rect)
            if not parts:
                continue
            left, top, right, bottom = rect
            if readings is None:
                words = read_cell(image.crop((left+3, top+3, right-3, bottom-3)))
            else:
                words = readings[len(found)]["words"]
            agreed = ([w for w, _ in words] == [t["text"] for t in parts]
                      and all(80 <= confidence <= 100 for _, confidence in words))
            found.append(dict(row=i, col=j, box=rect, parts=parts, words=words, agreed=agreed))
    return found


def contextual_mask(record, labels):
    grid = [row.copy() for row in record["proposal"]]
    verified = verified_grid(grid, record["checks"])
    for axis in labels:
        i, j = axis["row"], axis["col"]
        if grid[i][j] or (i == 0) == (j == 0):
            raise ValueError("Context cannot replace a token or insert a data cell")
        parts = axis["parts"]
        token = dict(text=" ".join(t["text"] for t in parts), parts=parts)
        # Even a disputed label can make an otherwise valid one ambiguous.
        grid[i][j] = token
        if axis["agreed"]:
            verified[i][j] = token
    masked = mask_values(grid, verified)
    for before, after in zip(record["masked"], masked, strict=True):
        if any(a and a != b for a, b in zip(before, after, strict=True)):
            raise ValueError("Lost a previously accepted cell")
    return masked


def process(pdf, *, replay=False):
    path = ROOT / "input" / (pdf+".json")
    page, key = load_page(path)
    native = json.loads(path.with_suffix(".native").read_bytes())
    pred = json.loads((ROOT / "predictions" / (pdf+".json")).read_bytes())
    if (key != pred["fingerprint"] or any(p["digest"] != page["digest"] for p in (native, pred))):
        raise ValueError(f"Stale context source: {pdf}")
    grids = additions(native["grids"], pred["grids"], pred["detections"])
    checks = checked_tables(pdf, key, page["digest"], grids)
    target = ROOT / "context" / (pdf+".json")
    previous = json.loads(target.read_bytes()) if replay else None
    results = []
    if grids:
        image = Image.open(path.with_suffix(".png")).convert("L")
    for k, record in enumerate(checks):
        grid = record["proposal"]
        evidence(page, [grid], True)
        bounds = pred["detections"][pred["grids"].index(grid)]
        if not replay:
            # Re-read the original cells before using a saved decision.
            fresh = json.loads(json.dumps(verify_grid(image, bounds, grid), allow_nan=False))
            if fresh != record["checks"]:
                raise ValueError(f"Changed independent readings: {pdf}")
        readings = previous["tables"][k]["axes"] if replay else None
        labels = axes(page, image, bounds, grid, readings)
        results.append(dict(original=record, axes=labels, masked=contextual_mask(record, labels)))
    result = dict(fingerprint=key, digest=page["digest"], tables=results, review_only=True)
    if replay:
        if result != previous:
            raise ValueError(f"Changed context evidence: {pdf}")
    else:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(result, allow_nan=False, indent=2) + "\n")
    return results


if __name__ == "__main__":
    paths = sorted((ROOT / "input" / "tables").glob("*.pdf.json"))
    if not paths:
        raise ValueError("No table inputs")
    totals = Counter()
    for path in paths:
        for table in process("tables/" + path.stem):
            totals["grids"] += 1
            totals["accepted_labels"] += sum(a["agreed"] for a in table["axes"])
            totals["values"] += sum(bool(t) for row in table["masked"][1:] for t in row[1:])
    print(len(paths), "pages", totals)
