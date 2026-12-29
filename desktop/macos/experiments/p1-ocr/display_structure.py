"""Image-only decomposition of unresolved displays. Each part retains its page box."""

import json
from statistics import median

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from fallback import intersects
from formula_net import FormulaNet
from math_review import review
from specialist import MathRecognizer
from verify_cells import read_cell


def runs(mask, gap=1):
    pts = np.flatnonzero(mask)
    if not len(pts):
        return []
    groups = np.split(pts, np.where(np.diff(pts) > gap)[0]+1)
    return [(int(g[0]), int(g[-1])+1) for g in groups]


def bands(ink):
    return runs(ink.sum(axis=1) > 1, 4)


def determinants(ink):
    bars = runs(ink.mean(axis=0) >= .55, 4)
    if not 2 <= len(bars) <= 10 or len(bars) % 2:
        return None
    # Every determinant must be square with the same number of rows.
    parts = []
    size = 0
    for (a, left), (right, b) in zip(bars[::2], bars[1::2], strict=True):
        if right-left < 40 or max(left-a, b-right) > 8:
            return None
        left += 2
        right -= 2
        block = ink[:, left:right]
        rows = bands(block)
        if not 2 <= len(rows) <= 8 or (size and len(rows) != size):
            return None
        size = len(rows)
        height = median(end-start for start, end in rows)
        if height < 10:
            return None
        cuts = [left+(x+y)//2 for x, y in runs(~block.any(axis=0))
                if x and y < right-left and y-x >= .7*height]
        if len(cuts) != size-1:
            return None
        if parts:
            parts.append(("operator", [previous+2, 0, a-2, ink.shape[0]]))
        elif ink[:, :max(0, a-2)].any():
            return None
        for top, bottom in rows:
            for x, end in zip([left, *cuts], [*cuts, right], strict=True):
                if not ink[top:bottom, x:end].any():
                    return None
                parts.append(("entry", [x, max(0, top-3), end, min(ink.shape[0], bottom+3)]))
        previous = b
    # Never drop a trailing factor. Permit only a small punctuation mark.
    tail = ink[:, previous+2:]
    if tail.any() and (tail.any(axis=0).sum() > 12 or tail.any(axis=1).sum() > 12):
        return None
    return "determinants", size, parts


def decompose(ink):
    h, w = ink.shape
    matrix = determinants(ink)
    if matrix:
        return matrix
    rows = bands(ink)
    if 2 <= len(rows) <= 6 and all(b-a >= 12 for a, b in rows):
        return "continuation", 0, [("line", [0, max(0, a-3), w, min(b+3, h)]) for a, b in rows]
    # Separate two complete vertical systems and an intervening connective.
    gaps = [(x, y) for x, y in runs(~ink.any(axis=0)) if x > .2*w and y < .8*w and y-x > .12*h]
    if len(gaps) == 2:
        (a, b), (c, d) = gaps
        left, right = bands(ink[:, :a]), bands(ink[:, d:])
        if all(2 <= len(group) <= 6 for group in (left, right)) and c-b >= 10:
            parts = [("left", [0, y-2, a+2, z+2]) for y, z in left]
            parts.append(("word", [b-2, 0, c+2, h]))
            parts.extend(("right", [d-2, y-2, w, z+2]) for y, z in right)
            return "systems", 0, parts
    return "unresolved", 0, []


def plan(image, base, run, drafts):
    regions = base["regions"] + base["extra"]["wide"] + [r for r in run["drafts"] if "index" not in r]
    parents = {r["parent"] for r in regions if "parent" in r}
    plans = []
    for i, (region, text) in enumerate(zip(regions, drafts, strict=True)):
        if text or i in parents or region["kind"] != "display":
            continue
        x, y, r, b = region["box"]
        # Detector padding can clip the left or right bar of a determinant.
        expanded = [max(0, x-18), y, min(r+18, image.width), b]
        if not any(i != j and intersects(expanded, other["box"]) for j, other in enumerate(regions)):
            x, y, r, b = expanded
        ink = np.asarray(image.crop((x, y, r, b))) < 165
        method, size, parts = decompose(ink)
        result = []
        for role, (l, t, right, bottom) in parts:
            rect = [max(x, x+l), max(y, y+t), min(r, x+right), min(b, y+bottom)]
            if rect[0] >= rect[2] or rect[1] >= rect[3]:
                raise ValueError("Invalid structure box")
            result.append(dict(role=role, box=rect))
        plans.append(dict(index=i, method=method, size=size, parts=result))
    return plans


def decode(image, item, primary, secondary):
    crop = image.crop(item["box"])
    if item["role"] == "word":
        return dict(words=read_cell(crop))
    first, stop = primary.decode(crop.convert("RGB"))
    second, end = secondary.decode(crop)
    return dict(primary=first, stop=stop, secondary=second, end=end)


def main():
    primary, secondary = FormulaNet(), MathRecognizer()
    for group in ("old_scans_math", "arxiv_math"):
        dest = ROOT / "structure-math" / group
        dest.mkdir(parents=True, exist_ok=True)
        for path in sorted((ROOT/"input"/group).glob("*.pdf.json")):
            page, key = load_page(path)
            base, run, drafts = review(group+"/"+path.stem)
            image = Image.open(path.with_suffix(".png")).convert("L")
            plans = plan(image, base, run, drafts)
            readings = [[decode(image, item, primary, secondary) for item in p["parts"]] for p in plans]
            if plans:
                print(path.stem, [(p["method"], len(p["parts"])) for p in plans], flush=True)
            result = dict(digest=page["digest"], fingerprint=key, plans=plans, readings=readings, review_only=True)
            (dest/path.name).write_text(json.dumps(result, allow_nan=False, indent=2)+"\n")


if __name__ == "__main__":
    main()
