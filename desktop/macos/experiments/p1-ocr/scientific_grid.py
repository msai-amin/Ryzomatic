"""Repeated-rule numeric blocks on scanned pages. No text or reference input."""

from statistics import median

import cv2
import numpy as np

from display_structure import runs
from ruled_headers import line


def inkmap(image):
    return cv2.adaptiveThreshold(np.asarray(image), 1, cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
                                 cv2.THRESH_BINARY_INV, 51, 32)


def dividers(ink):
    height, width = ink.shape
    lines = cv2.dilate(ink, np.ones((1, 3), np.uint8))
    lines = cv2.morphologyEx(lines, cv2.MORPH_CLOSE, np.ones((8, 1), np.uint8))
    lines = cv2.morphologyEx(lines, cv2.MORPH_OPEN, np.ones((max(80, height//18), 1), np.uint8))
    stats = cv2.connectedComponentsWithStats(lines)[2][1:].tolist()
    # Closing can turn tightly aligned digit stems into a false divider.
    # Demand continuous support in the *unclosed* raster as well.
    return sorted((x+w//2, y, y+h) for x,y,w,h,_ in stats
                  if 2 <= w < 24 and width*.02 < x < width*.98
                  and line(ink, x+w//2, y, y+h) >= .9)


def blocks(ink):
    # Find contiguous runs of at least three equal-width columns. The
    # shared vertical extent excludes parents spanning several children.
    lines = dividers(ink)
    found = set()
    for _, y, b in lines:
        active = sorted((x, t, d) for x,t,d in lines if t <= (y+b)/2 <= d)
        for i in range(len(active)-3):
            step = active[i+1][0]-active[i][0]
            if step < 32 or i and abs(active[i][0]-active[i-1][0]-step) < .08*step:
                continue
            group = [active[i]]
            for line in active[i+1:]:
                if abs(line[0]-group[-1][0]-step) > .08*step:
                    break
                group.append(line)
            if len(group) < 4:
                continue
            edges = [x for x,_,_ in group]
            top, end = max(t for _,t,_ in group), min(d for _,_,d in group)
            if end-top < 80:
                continue
            # A last open column is a hypothesis, not a measured boundary.
            # Require row support below and never extrapolate past another rule.
            right = edges[-1] + round(median(np.diff(edges).tolist()))
            if right < ink.shape[1] and not any(edges[-1] < x <= right for x,_,_ in active):
                edges.append(right)
            found.add((top, end, tuple(edges), len(group)))
    # A stray short line can split a block for only one seed. Discard
    # contained subgrids rather than counting the same printed cells twice.
    def contained(a, b):
        overlap = min(a[1], b[1])-max(a[0], b[0])
        return set(a[2]) < set(b[2]) and overlap >= .95*(a[1]-a[0])
    return sorted(block for block in found if not any(contained(block, other) for other in found))


def stripes(ink, left, right, top, end):
    strip = ink[top:end, left+3:right-3]
    for y, b in runs(strip.sum(axis=1) > 1, 2):
        if not 8 <= b-y <= min(90, .48*(right-left)):
            continue
        cols = runs(strip[y:b].any(axis=0))
        if len(cols) < 2 or cols[-1][1]-cols[0][0] < b-y:
            continue
        # A lone, remote fleck must not become an integer prefix. Never
        # discard a dot-sized mark or a horizontal sign.
        first, last = cols[0]
        if (cols[1][0]-last > b-y and last-first < .18*(b-y)
                and strip[y:b,first:last].sum() <= 4):
            cols = cols[1:]
        yield [left+3+cols[0][0], top+y, left+3+cols[-1][1], top+b]


def aligned_rows(columns, minimum=3):
    # Use local baselines rather than a single flat cut across the page.
    # Any competing cell in the same band vetoes that entire band.
    marks = sorted(((b+y)/2, j, [x,y,r,b]) for j,col in enumerate(columns) for x,y,r,b in col)
    if not marks:
        return []
    size = median(b-y for _,_,(_,y,_,b) in marks)
    bands = []
    for center, col, box in marks:
        if not .66*size <= box[3]-box[1] <= 1.5*size:
            continue
        if not bands or center-bands[-1][0][0] > .72*size:
            bands.append([])
        bands[-1].append((center,col,box))
    rows = []
    for band in bands:
        cells = {col: box for _,col,box in band}
        if len(cells) != len(band) or len(cells) < minimum:
            continue
        rows.append([cells.get(j) for j in range(len(columns))])
    return rows


def split_joined(ink, rows, edges):
    # A bleed between adjacent numbers can turn two bands into one. Use
    # corroborating columns to locate both lines, never just a large gap.
    for i in range(1,len(rows)-2):
        for j,(l,r) in enumerate(zip(edges,edges[1:])):
            if rows[i][j] or rows[i+1][j] or not (rows[i-1][j] and rows[i+2][j]):
                continue
            bands = []
            for row in rows[i:i+2]:
                nearby = [v for v in row if v]
                bands.append(tuple(round(median(v[k] for v in nearby)) for k in (1,3)))
            (a,b), (c,d) = bands
            h = min(b-a,d-c)
            if not 2 <= c-b <= h/2:
                continue
            strip = ink[:,l+3:r-3]
            bridge = strip[b:c]
            if not bridge.any(axis=1).all() or bridge.sum(axis=1).max() > .22*h:
                continue
            parts = []
            for y,z in bands:
                cols = runs(strip[y:z].any(axis=0))
                if len(cols)<2 or strip[y:z].sum() < .35*h*h:
                    break
                parts.append([l+3+cols[0][0], y, l+3+cols[-1][1], z])
            if len(parts)==2 and abs(parts[0][0]-parts[1][0]) < h*.25:
                rows[i][j], rows[i+1][j] = parts


def reconstruct(image):
    ink = inkmap(image)
    for top, end, edges, measured in blocks(ink):
        cols = [list(stripes(ink,l,r,top,end)) for l,r in zip(edges,edges[1:])]
        rows = aligned_rows(cols)
        if len(rows) < 3:
            continue
        if len(edges) > measured and sum(row[-1] is not None for row in rows) < 3:
            edges = edges[:-1]
            rows = aligned_rows(cols[:-1])
        if len(rows) >= 3:
            split_joined(ink, rows, edges)
            yield dict(top=top, bottom=end, edges=edges, measured=measured, rows=rows)
