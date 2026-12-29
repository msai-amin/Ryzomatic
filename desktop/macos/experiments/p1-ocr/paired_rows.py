"""Recover repeated two-line records without converting dash leaders to data."""

from statistics import median

from display_structure import runs
from scientific_grid import blocks, inkmap


def bands(ink, left, right, top, bottom):
    # Keep grouping braces outside the first pass. Inspect the excluded
    # margins across the entire pair before admitting either line.
    margin = round((right-left)*.10)
    strip = ink[top:bottom,left+margin:right-margin]
    for y,b in runs(strip.sum(axis=1) > 1, 2):
        columns = runs(strip[y:b].any(axis=0))
        if len(columns) < 2:
            continue
        x, r = columns[0][0], columns[-1][1]
        if x < 2 or r > strip.shape[1]-2 or r-x < b-y:
            continue
        yield [left+margin+x, top+y, left+margin+r, top+b]


def complete_lines(ink, edges, top, bottom):
    marks = sorted((m[3],j,m) for j,(l,r) in enumerate(zip(edges,edges[1:]))
                   for m in bands(ink,l,r,top,bottom))
    heights = [b-y for b,_,(_,y,_,_) in marks if b-y >= 8]
    if not heights:
        return
    height = median(heights)
    groups = []
    for base,j,box in marks:
        if not groups or base-groups[-1][0][0] > .36*height:
            groups.append([])
        groups[-1].append((base,j,box))
    for group in groups:
        cells = {j:box for _,j,box in group}
        if len(cells) != len(group) or len(cells) != len(edges)-1:
            continue
        row = []
        for j in range(len(cells)):
            x,y,r,b = cells[j]
            if .65*height <= b-y <= 1.4*height:
                row.append(cells[j])
            elif b-y <= .42*height and len(runs(ink[y:b,x:r].any(axis=0))) >= 4:
                row.append(None)
            else:
                break
        if len(row) == len(cells) and any(row):
            yield row


def bracketed(ink, edges, first, second):
    a,b = ([v for v in line if v] for line in (first,second))
    y = min(v[1] for v in a)
    end = max(v[3] for v in b)
    height = median(z-t for _,t,_,z in a+b)
    if not 1.8*height <= end-y <= 2.65*height:
        return False
    if max(v[3] for v in a) > min(v[1] for v in b):
        return False
    # A brace spans both rows. Reject isolated ink in a margin (e.g.
    # a minus sign), rather than verifying a clipped positive number.
    for j,(l,r) in enumerate(zip(edges,edges[1:])):
        margin = round((r-l)*.10)
        if margin <= 6:
            return False
        left = ink[y:end,l+6:l+margin]
        right = ink[y:end,r-margin:r-6]
        if right.any() or (j and left.any()):
            return False
        if not j and left.any(axis=1).mean() < .8:
            return False
    return True


def paired(ink, edges, top, end):
    lines = list(complete_lines(ink,edges,top,end))
    pairs = [i for i in range(len(lines)-1) if bracketed(ink,edges,lines[i],lines[i+1])]
    if len(pairs) < 3 or any(b-a != 2 for a,b in zip(pairs,pairs[1:])):
        return
    rows = lines[pairs[0]:pairs[-1]+2]
    starts = [min(v[1] for v in line if v) for line in rows[::2]]
    steps = [b-a for a,b in zip(starts,starts[1:])]
    pitch = median(steps)
    if any(abs(s-pitch) > pitch*.15 for s in steps):
        return
    return rows


def reconstruct_pairs(image):
    ink = inkmap(image)
    for top,end,edges,measured in blocks(ink):
        # Do not extrapolate a final column on a sparse pair.
        limits = edges[:measured]
        rows = paired(ink,limits,top,end)
        if rows:
            yield dict(top=top,bottom=end,edges=limits,measured=measured,rows=rows)
