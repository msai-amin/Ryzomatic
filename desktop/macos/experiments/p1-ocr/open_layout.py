"""Measure open tables independently of the proposed text and audit labels."""

from statistics import median

import cv2
import numpy as np

from display_structure import runs
from predict import boxes, contains, crop_box, grid


def geometry(model, image, page, bounds, frozen):
    area = crop_box(image, bounds, 20)
    objects = list(boxes(model, image.crop(area)))
    if grid(objects, page["tokens"], area) != frozen:
        raise ValueError("Changed structure prediction")
    return model_shape(objects, area)


def model_shape(objects, area):
    rows = sorted((round(t+area[1]), round(b+area[1])) for k, (_, t, _, b) in objects if k == 2)
    cols = sorted((round(l+area[0]), round(r+area[0])) for k, (l, _, r, _) in objects if k == 1)
    sections = {3: [], 4: [], 5: []}
    for kind, (_, top, _, bottom) in objects:
        if kind in sections:
            sections[kind].extend(i for i, (a, b) in enumerate(rows)
                                  if top+area[1] < (a+b)/2 < bottom+area[1])
    return dict(rows=rows, cols=cols, headers=sorted(set(sections[3])),
                parents=sorted(set(sections[4])), spanning=sorted(set(sections[5])))


def separated(intervals):
    return (all(b-a >= 10 for a, b in intervals)
            and all(b-c <= .2*min(b-a, d-c) for (a, b), (c, d) in zip(intervals, intervals[1:])))


def distinct_rows(objects, area, page):
    """Reconcile duplicate row geometry, but never emit values from those rows."""
    def size(box):
        return max(0, box[2]-box[0])*max(0, box[3]-box[1])

    def source(box):
        centers = []
        for token in page["tokens"]:
            x, y, r, b = token["box"]
            if contains(box, (x+r)/2-area[0], (y+b)/2-area[1]):
                centers.append(token["start"])
        return centers

    rows, withheld = [], []
    for rect in sorted((box for k, box in objects if k == 2), key=lambda b: b[1]):
        if rows:
            old = rows[-1]
            common = (max(old[0], rect[0]), max(old[1], rect[1]),
                      min(old[2], rect[2]), min(old[3], rect[3]))
            if size(common) > 0 and size(common) >= .8*(size(old)+size(rect)-size(common)):
                tokens = source(common)
                if tokens and tokens == source(old) == source(rect):
                    rows[-1] = common
                    withheld.append(len(rows)-1)
                    continue
        rows.append(rect)
    return [(k, b) for k, b in objects if k != 2] + [(2, b) for b in rows], withheld


def tracks(ink, shape, allow_pair=False):
    rows, cols = shape["rows"], shape["cols"]
    pair = allow_pair and len(cols) == 2 and len(rows) >= 5 and shape["headers"] == [0] and not shape["parents"]
    if (len(rows) < 4 or (len(cols) < 3 and not pair) or not separated(rows) or not separated(cols)
            or min(rows[0][0], cols[0][0]) < 0 or rows[-1][1] > ink.shape[0] or cols[-1][1] > ink.shape[1]
            or shape["spanning"] or not shape["headers"] or shape["headers"] != list(range(len(shape["headers"])))):
        return None
    x, y = max(0, cols[0][0]-16), max(0, rows[0][0]-16)
    r, b = min(ink.shape[1], cols[-1][1]+16), min(ink.shape[0], rows[-1][1]+16)
    region = ink[y:b, x:r].astype(np.uint8)
    # Exclude rules from whitespace estimates, not glyphs on a dense baseline.
    kernel = np.ones((1, max(24, (r-x)//12)), np.uint8)
    horizontal = cv2.morphologyEx(region, cv2.MORPH_OPEN, kernel)
    tilted = cv2.morphologyEx(cv2.dilate(region, np.ones((3, 1), np.uint8)), cv2.MORPH_OPEN, kernel)
    rules = runs((horizontal.mean(1) > .3) | (tilted.mean(1) > .70), 4)
    vertical = runs(region.mean(0) > .73, 4)
    for a, end in rules:
        region[max(0, a-2):end+2] = 0
    for a, end in vertical:
        region[:, max(0, a-2):end+2] = 0
    # Do not map a lost header or collapsed body row by nearest neighbor.
    lines = [(a+y, end+y) for a, end in runs(region.sum(1)>2, 3)
             if end-a >= 6 and rows[0][0] <= (a+end)/2+y <= rows[-1][1]]
    if len(lines) != len(rows) or not all(t < (a+z)/2 < b for (a, z), (t, b) in zip(lines, rows)):
        return None
    height = median(z-a for a, z in lines)
    if any(not .52*height <= z-a <= 1.55*height for a, z in lines[len(shape["headers"]):]):
        return None
    strips = []
    for a, z in lines:
        strips.append([(l+x, end+x) for l, end in runs(region[a-y:z-y].sum(0)>1, round(height))
                       if end-l >= 2])
    if pair and (rules or vertical or any(len(strip) != 2 for strip in strips)):
        return None
    return dict(lines=lines, strips=strips, height=height, vertical=[x+(a+z)//2 for a, z in vertical],
                rules=[(a+y, z+y) for a, z in rules])


def aligned_columns(body, height):
    # A column must repeat a physical left, right or center alignment.
    for column in zip(*body, strict=True):
        anchors = ([l for l, r in column], [r for l, r in column], [(l+r)/2 for l, r in column])
        if min(max(xs)-min(xs) for xs in anchors) > 1.3*height:
            return False
    return True


def pair_region(ink, bounds):
    """Find a single isolated two-column run with a visibly heavier title line."""
    x, y, r, b = bounds
    area = ink[y:b, x:r]
    blocks, current = [], []
    for a, end in runs(area.sum(1) > 2, 3):
        height = end-a
        if height < 6:
            continue
        words = [(l, z) for l, z in runs(area[a:end].sum(0) > 1, height) if z-l >= 2]
        if len(words) != 2 or (current and a-current[-1][1] > 2.5*height):
            blocks.append(current)
            current = []
        if len(words) == 2:
            current.append((a, end, words))
    candidates = []
    for group in blocks + [current]:
        if len(group) < 5:
            continue
        height = median(z-a for a, z, _ in group)
        words = [w for _, _, w in group]
        if (not aligned_columns(words[1:], height)
                or min(w[1][0] for w in words)-max(w[0][1] for w in words) < 2*height):
            continue
        densities = [[area[a:end, l:z].mean() for l, z in pair] for a, end, pair in group]
        if any(col[0] < median(col[1:])+.05 for col in zip(*densities)):
            continue
        pad = round(height/3)
        rect = [x+min(w[0][0] for w in words)-pad, y+group[0][0]-pad,
                x+max(w[1][1] for w in words)+pad, y+group[-1][1]+pad]
        if x <= rect[0] and y <= rect[1] and rect[2] <= r and rect[3] <= b:
            candidates.append((rect, len(group)))
    return candidates[0] if len(candidates) == 1 else None


def open_rects(shape, measured):
    if (not measured or measured["vertical"] or shape["parents"] or shape["headers"] != [0]):
        return {}
    cols, rows = shape["cols"], shape["rows"]
    lines, strips, height = measured["lines"], measured["strips"], measured["height"]
    complete = [i for i, strip in enumerate(strips) if len(strip) == len(cols)]
    if (len(complete) < 4 or complete[0] != 0 or any(len(strip)>len(cols) for strip in strips)
            or not aligned_columns([strips[i] for i in complete[1:]], height)):
        return {}
    # Intersect the whitespace gutters across all complete lines. Never
    # assign a centered or sparse row by interpolating the nearest column.
    intervals = [(min(l for l, _ in col), max(r for _, r in col))
                 for col in zip(*(strips[i] for i in complete), strict=True)]
    cuts = []
    for j, ((_, left), (right, _)) in enumerate(zip(intervals, intervals[1:])):
        separator = (cols[j][1]+cols[j+1][0])/2
        if right-left < height or not left < separator < right:
            return {}
        cuts.append((left+right)//2)
    xs = [min(cols[0][0], intervals[0][0])-5, *cuts, max(cols[-1][1], intervals[-1][1])+5]
    ys = [min(rows[0][0], lines[0][0])-4]
    for (_, a), (b, _) in zip(lines, lines[1:]):
        if b-a < 2:
            return {}
        ys.append((a+b)//2)
    ys.append(max(rows[-1][1], lines[-1][1])+4)
    result = {}
    for i in complete:
        top, bottom = ys[i:i+2]
        for a, b in measured["rules"]:
            if top <= b <= lines[i][0]:
                top = b+1
            if lines[i][1] <= a <= bottom:
                bottom = a-1
        for j, (l, end) in enumerate(strips[i]):
            if not cols[j][0] <= (l+end)/2 <= cols[j][1]:
                return {}
            result[(i, j)] = [xs[j], top, xs[j+1], bottom]
    return result


def parent_rects(shape, measured):
    """Projected section titles must precede visibly indented, populated rows."""
    parents, cols = shape["parents"], shape["cols"]
    if not measured or not parents or parents[0] != len(shape["headers"]):
        return {}
    strips, lines = measured["strips"], measured["lines"]
    height = measured["height"]
    result = {}
    for parent, stop in zip(parents, [*parents[1:], len(lines)], strict=True):
        if len(strips[parent]) != 1 or stop-parent < 3:
            return {}
        origin, end = strips[parent][0]
        if end >= cols[0][1]:
            return {}
        starts = []
        for i in range(parent, stop):
            if i > parent:
                if len(strips[i]) != len(cols):
                    return {}
                if any(not a <= (l+r)/2 <= b for (l, r), (a, b) in zip(strips[i], cols, strict=True)):
                    return {}
                starts.append(strips[i][0][0])
            l, r = strips[i][0]
            t, b = lines[i]
            top = max(t-5, (lines[i-1][1]+t)//2)
            bottom = min(b+6, (lines[i+1][0]+b)//2) if i+1 < len(lines) else b+5
            right = min([r+5, *[v-2 for v in measured["vertical"] if v>r]])
            bottom = min([bottom, *[a-1 for a, _ in measured["rules"] if a>=b]])
            if right <= l or bottom <= top:
                return {}
            result[(parent, i)] = [min(cols[0][0], origin)-13, top, right, bottom]
        if min(starts)-origin < .6*height or max(starts)-min(starts) > .5*height:
            return {}
    return result


def consensus(shape, original, independent, allow_pair=False):
    first_tracks = tracks(original, shape, allow_pair)
    second_tracks = tracks(independent, shape, allow_pair)
    result = []
    for measure in (open_rects, parent_rects):
        first = measure(shape, first_tracks)
        second = measure(shape, second_tracks)
        if (first.keys() != second.keys()
                or any(abs(a-b) > 5 for key in first for a, b in zip(first[key], second[key], strict=True))):
            result.append({})
        else:
            result.append(second)
    cells, groups = result
    marks = {}
    for i, j in cells:
        marks[i, j] = []
        for measured in (first_tracks, second_tracks):
            l, r = measured["strips"][i][j]
            t, b = measured["lines"][i]
            marks[i, j].append([l, t, r, b])
    return cells, groups, marks
