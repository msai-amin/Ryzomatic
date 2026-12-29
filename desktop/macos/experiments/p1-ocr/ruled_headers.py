"""Recover bounded header spans from rule geometry, never from repeated text."""

import json

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT, evidence, load_page
from formula_net import session
from predict import boxes, contains, crop_box, grid
from verify_cells import inside, read_cell


def rules(ink):
    # Retain long line segments, suppressing glyph stems. A short missing
    # segment in a column rule is potential evidence of a spanning cell.
    def vertical(mask):
        height = mask.shape[0]
        kernel = np.ones((max(14, height//12), 1), np.uint8)
        lines = cv2.morphologyEx(mask, cv2.MORPH_OPEN, kernel)
        points = np.flatnonzero(lines.mean(axis=0) >= .42)
        return [int(round(group.mean())) for group in np.split(points, np.where(np.diff(points)>6)[0]+1)
                if len(group)]
    return vertical(ink), vertical(ink.T)


def line(ink, x, top, bottom):
    stripe = ink[top+4:bottom-4, max(0, x-3):x+4]
    return float(stripe.any(axis=1).mean()) if stripe.size else 0


def lattice(image, bounds):
    x, y, r, b = bounds
    # The detector can stop inside a wide border cell. Enlarge only the
    # search window, not the permitted gap in the physical rule.
    pad = min(64, max(32, round(.045*(r-x))))
    left, top = max(0, x-pad), max(0, y-pad)
    ink = (np.asarray(image.crop((left, top, min(image.width, r+pad), min(image.height, b+pad)))) < 165)
    ink = ink.astype(np.uint8)
    cols, rows = rules(ink)
    if len(cols) < 3 or len(rows) < 3:
        return None
    if (min(np.diff(cols)) < 14 or min(np.diff(rows)) < 14
            or max(abs(cols[0]+left-x), abs(cols[-1]+left-r), abs(rows[0]+top-y), abs(rows[-1]+top-b)) > pad):
        return None
    return ink, cols, rows, left, top


def local_span(ink, parent, children, overprint=()):
    """Find the physical junctions, independently of complete table detection."""
    x, y, r, mid = parent
    end = children[0][3]
    if (min(mid-y, end-mid) < 14 or len(children) < 2
            or any(c[3] != end or c[2]-c[0] < 14 for c in children)):
        return None

    def locate(profile, estimates):
        points = np.flatnonzero(profile >= .92)
        rules = [int(round(cluster.mean())) for cluster in np.split(points, np.where(np.diff(points)>4)[0]+1)
                 if len(cluster)]
        margin = min(36, .32*min(np.diff(estimates)))
        fitted = [p for p in rules if estimates[0]-margin <= p <= estimates[-1]+margin]
        if len(fitted) != len(estimates) or any(abs(a-b)>margin for a, b in zip(fitted, estimates)):
            return None
        return fitted

    inset = min((r-x)//8, 32)
    rows = locate(ink[:, x+inset:r-inset].mean(1), [y, mid, end])
    if not rows:
        return None
    cols = locate(ink[rows[1]+5:rows[2]-5, :].mean(0), [x, *[c[2] for c in children]])
    if not cols:
        return None
    # A parent word often crosses the inferred child divider. Only discount
    # short glyph strokes inside independently reread, crossing words.
    x0, y0 = cols[0], rows[0]
    patch = ink[y0:rows[-1]+1, x0:cols[-1]+1].copy()
    for divider in cols[1:-1]:
        stripe = ink[y0+4:rows[1]-4, divider-3:divider+4]
        for col in stripe.T:
            gaps = np.flatnonzero(~col.astype(bool))
            if np.diff(np.r_[-1, gaps, len(col)]).max()-1 >= .25*len(col):
                return None
        for token in overprint:
            a, t, c, z = token["box"]
            if a < divider < c:
                patch[max(4, int(t)-y0):min(rows[1]-y0-4, int(z)+1-y0),
                      divider-x0-3:divider-x0+4] = 0
    if spans(patch, [v-x0 for v in cols], [v-y0 for v in rows]) != [(0, 0, len(children))]:
        return None
    return [[cols[0], rows[0], cols[-1], rows[1]],
            *[[l, rows[1], right, rows[2]] for l, right in zip(cols, cols[1:])]]


def spans(ink, cols, rows):
    """A parent needs complete top/bottom edges, closed children and a divided body."""
    result = []
    for i in range(min(3, len(rows)-2)):
        top, mid, bottom = rows[i:i+3]
        edges = [line(ink, x, top, mid) for x in cols]
        active = [j for j, coverage in enumerate(edges) if coverage >= .92]
        for l, r in zip(active, active[1:]):
            if r-l < 2 or max(edges[l+1:r]) > .08:
                continue
            # A damaged or missing ruling below the parent cannot define
            # two separate children. Reject partial lines and nested spans.
            if any(line(ink, x, mid, bottom) < .92 for x in cols[l:r+1]):
                continue
            if any(line(ink.T, y, cols[j], cols[j+1]) < .92
                   for j in range(l, r) for y in (top, mid, bottom)):
                continue
            result.append((i, l, r))
    return result


def words_in(page, rect):
    result = []
    for token in page["tokens"]:
        x, y, r, b = token["box"]
        if contains(rect, (x+r)/2, (y+b)/2):
            if not inside(token, rect):
                return []
            result.append(token)
    # Group separate lines first, then words from left to right.
    lines = []
    for t in sorted(result, key=lambda word: word["box"][1]):
        _, top, _, end = t["box"]
        if not lines or top >= lines[-1][0]["box"][3] - .35*(end-top):
            lines.append([])
        lines[-1].append(t)
    ordered = [t for row in lines for t in sorted(row, key=lambda word: word["box"][0])]
    evidence(page, [[ordered]], True)
    return ordered


def heading(page, image, rect):
    tokens = words_in(page, rect)
    x, y, r, b = rect
    words = read_cell(image.crop((x+3, y+3, r-3, b-3)))
    exact = (bool(tokens) and [t["text"] for t in tokens] == [s for s, _ in words]
             and all(80 <= c <= 100 for _, c in words))
    return dict(box=rect, tokens=tokens, words=words, exact=exact)


def hierarchy(page, image, bounds):
    layout = lattice(image, bounds)
    if not layout:
        return []
    ink, cols, rows, left, top = layout
    results = []
    for i, start, stop in spans(ink, cols, rows):
        def box(row, a, b):
            return [left+cols[a], top+rows[row], left+cols[b], top+rows[row+1]]

        parent = heading(page, image, box(i, start, stop))
        children = [heading(page, image, box(i+1, j, j+1)) for j in range(start, stop)]
        names = [tuple(t["text"] for t in cell["tokens"]) for cell in children]
        # Reject blank titles, numeric body cells and ambiguous siblings.
        verified = (all(cell["exact"] and any(t["text"].isalpha() for t in cell["tokens"])
                        for cell in [parent, *children]) and len(set(names)) == len(names))
        results.append(dict(row=i, start=start, stop=stop, parent=parent, children=children,
                            corroborated=verified))
    return results


def model_spans(objects, offset):
    """Keep span predictions as separate, untrusted hypotheses on open tables."""
    rows = sorted((box for kind, box in objects if kind == 2), key=lambda b: b[1]+b[3])
    cols = sorted((box for kind, box in objects if kind == 1), key=lambda b: b[0]+b[2])
    heads = [b for k, b in objects if k == 3]
    for label, (x, y, r, b) in objects:
        if label != 5 or not any(contains(h, (x+r)/2, (y+b)/2) for h in heads):
            continue
        group = [i for i, (a, _, c, _) in enumerate(cols) if x < (a+c)/2 < r]
        upper = [i for i, (_, a, _, c) in enumerate(rows) if y < (a+c)/2 < b]
        if (len(group) < 2 or group != list(range(group[0], group[-1]+1))
                or not upper or upper[-1]+2 >= len(rows)):
            continue
        child = upper[-1]+1
        if not any(contains(h, (x+r)/2, (rows[child][1]+rows[child][3])/2) for h in heads):
            continue
        def rect(i, j, left, end):
            return [round(cols[left][0]+offset[0]), round(rows[i][1]+offset[1]),
                    round(cols[end][2]+offset[0]), round(rows[j][3]+offset[1])]
        yield dict(row=upper[0], start=group[0], stop=group[-1]+1,
                   parent=rect(upper[0], upper[-1], group[0], group[-1]),
                   children=[rect(child, child, k, k) for k in group])


def hypotheses(model, image, page, bounds, prior):
    area = crop_box(image, bounds, 20)
    objects = list(boxes(model, image.crop(area)))
    if grid(objects, page["tokens"], area) != prior:
        raise ValueError("Structure model did not reproduce frozen grid")
    result = []
    for span in model_spans(objects, area):
        rects = [span["parent"], *span["children"]]
        if any(not (0 <= x < r-8 <= image.width-8 and 0 <= y < b-8 <= image.height-8)
               for x, y, r, b in rects):
            continue
        result.append(dict(span, tokens=[words_in(page, box) for box in rects]))
    return result


def main():
    dest = ROOT / "header-review"
    dest.mkdir(exist_ok=True)
    model = session("structure/onnx/model.onnx")
    for path in sorted((ROOT/"input"/"tables").glob("*.pdf.json")):
        page, key = load_page(path)
        pred = json.loads((ROOT/"predictions"/"tables"/path.name).read_bytes())
        if pred["fingerprint"] != key or pred["digest"] != page["digest"]:
            raise ValueError(f"Stale detection: {path}")
        image = Image.open(path.with_suffix(".png")).convert("RGB")
        gray = image.convert("L")
        tables = [hierarchy(page, gray, bounds) for bounds in pred["detections"]]
        proposals = [hypotheses(model, image, page, bounds, prior)
                     for bounds, prior in zip(pred["detections"], pred["grids"], strict=True)]
        if any(tables) or any(proposals):
            print(path.stem, sum(map(len, tables)), sum(map(len, proposals)), flush=True)
        result = dict(digest=page["digest"], fingerprint=key, detections=pred["detections"],
                      tables=tables, proposals=proposals, review_only=True)
        (dest/path.name).write_text(json.dumps(result, allow_nan=False, indent=2)+"\n")


if __name__ == "__main__":
    main()
