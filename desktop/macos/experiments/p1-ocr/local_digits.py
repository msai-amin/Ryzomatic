"""Locate the complete ink between two local rules before numeric recognition."""

from statistics import median

import cv2
import numpy as np

from display_structure import runs
from paired_rows import reconstruct_pairs
from scientific_grid import inkmap, reconstruct


def rule(ink, edge, y, b):
    # A rule must continue beyond this line in both directions. A digit
    # stem resting against the edge cannot be removed in isolation.
    pad = (b-y)//2
    if y < pad or b+pad > ink.shape[0] or not 6 <= edge <= ink.shape[1]-7:
        return None
    strip = ink[y-pad:b+pad,edge-6:edge+7]
    lines = runs(strip.mean(axis=0) >= .90)
    if len(lines) == 1:
        a,z = lines[0]
        if z-a <= 5:
            return edge-6+a,edge-6+z


def trace(ink, row, left, right):
    boxes = [v for v in row if v]
    if len(boxes) < 2:
        return
    y,b = (round(median(v[k] for v in boxes)) for k in (1,3))
    h = b-y
    if not 10 <= h <= 32:
        return
    a,z = rule(ink,left,y,b),rule(ink,right,y,b)
    if not a or not z:
        return
    pad = round(.22*h)
    x,r = a[1]+1,z[0]-1
    field = ink[y-pad:b+pad,x:r]
    bands = [(t,d) for t,d in runs(field.any(axis=1))
             if t <= 2*pad and d >= h]
    if len(bands) != 1:
        return
    t,d = bands[0]
    if t == 0 or d == len(field) or not .75*h <= d-t <= 1.25*h:
        return
    start,_,width,_ = cv2.boundingRect(field[t:d])
    if start < 1 or start+width >= r-x or width < h:
        return
    return [x+start,y-pad+t,x+start+width,y-pad+d]


def localize(image, cells):
    result = [dict(c) for c in cells]
    observed = {(c["grid"],c["row"],c["column"]):c for c in result}
    grids = list(reconstruct(image)) or list(reconstruct_pairs(image))
    ink = inkmap(image)
    for g,grid in enumerate(grids):
        edges = grid["edges"][:grid["measured"]]
        for i,row in enumerate(grid["rows"]):
            for j,(l,r) in enumerate(zip(edges,edges[1:])):
                cell = observed.get((g,i,j))
                if cell and cell["supported"]:
                    continue
                box = trace(ink,row,l,r)
                if not box or not period(np.asarray(image.crop(box))):
                    continue
                if cell:
                    cell["local_box"] = box
                else:
                    result.append(dict(grid=g,row=i,column=j,box=box,localized=True,
                                       supported=False,literal=None,vision=[]))
    return result


def descender(gray, point):
    # A comma may be as compact as a period at low resolution. Reject a
    # tail below both digit baselines, not a single antialiased edge.
    x,z = point
    lo,hi = np.percentile(gray,[5,95])
    for fraction in (.4,.5):
        ink = gray < lo+(hi-lo)*fraction
        rows = [np.flatnonzero(p.any(axis=1)) for p in (ink[:,:x],ink[:,x:z],ink[:,z:])]
        if not all(len(r) for r in rows) or rows[1][-1] <= max(rows[0][-1],rows[2][-1]):
            return False
    return True


def period(gray):
    # Permit a two-pixel-high coarse point, never an implied separator.
    # Both cuts must reveal a single component with clear space above.
    def at(level):
        ink = (gray < level).astype(np.uint8)
        h,w = ink.shape
        stats = cv2.connectedComponentsWithStats(ink,connectivity=4)[2][1:].tolist()
        marks = [(x,x+dx) for x,y,dx,dy,area in stats
                 if .09*h <= dx <= .39*h and .09*h <= dy <= .39*h
                 and .33 <= dx/dy <= 2.6 and area >= dx*dy*.59
                 and y >= .6*h and y+dy >= .79*h and not ink[:y,x:x+dx].any()]
        if len(marks) != 1:
            return
        x,z = marks[0]
        for group in (ink[:,:x],ink[:,z:]):
            rows = np.flatnonzero(group.any(axis=1))
            if len(rows) < .65*h or rows[-1]+1 < .8*h:
                return
            if group.shape[1] < .32*h:
                return
        return x,z

    lo,hi = np.percentile(gray,[5,95])
    if hi-lo < 45:
        return
    a,b,c = (at(lo+(hi-lo)*level) for level in (.4,.5,.65))
    # A faint diagonal can break into isolated flecks at the darkest
    # cut. Still require a unique point at two adjacent contrast cuts.
    if b and (a or c):
        other = a or c
        if max(abs(i-j) for i,j in zip(other,b)) <= 1:
            return list(b)
