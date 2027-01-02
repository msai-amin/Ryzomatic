"""Recover fragmented, regularly spaced rules on bitonal pages only."""

from statistics import median

import cv2
import numpy as np

from display_structure import runs
from scientific_grid import aligned_rows, stripes


def tracks(ink):
    # Measure support in the original ink, not in the widened rule mask.
    tall = cv2.dilate(ink,np.ones((1,5),np.uint8))
    tall = cv2.morphologyEx(tall,cv2.MORPH_OPEN,np.ones((45,1),np.uint8))
    lines = []
    for l,r in runs(tall.mean(axis=0) > .09):
        x = (l+r)//2
        if r-l > 16 or x < 7 or x+7 >= ink.shape[1]:
            continue
        y = np.flatnonzero(tall[:,l:r].any(axis=1))
        top,end = int(y[0]),int(y[-1])+1
        if ink[top:end,x-6:x+7].any(axis=1).mean() >= .6:
            lines.append((x,top,end))
    # Require four intervals on the same pitch. Do not add inferred rules.
    i = 0
    while i+4 < len(lines):
        pitch = lines[i+1][0]-lines[i][0]
        j = i+1
        while j < len(lines) and abs(lines[j][0]-lines[j-1][0]-pitch) <= .09*pitch:
            j += 1
        if pitch < 40 or j-i < 5:
            i += 1
            continue
        chunk = lines[i:j]
        top = round(median(t for _,t,_ in chunk))
        end = round(median(b for _,_,b in chunk))
        edges = [x for x,_,_ in chunk]
        if end-top > 100:
            support = [ink[top:end,x-6:x+7].any(axis=1).mean() for x in edges]
            if min(support) >= .55 and median(support) >= .8:
                yield edges,top,end
        i = j-1


def sparse(ink,edges,row):
    boxes = [v for v in row if v]
    y,b = (round(median(v[k] for v in boxes)) for k in (1,3))
    for l,r,v in zip(edges,edges[1:],row):
        if v:
            continue
        field = ink[y:b,l+5:r-5]
        ys = np.flatnonzero(field.any(axis=1))
        if len(ys) < 1 or ys[0] < .55*(b-y) or len(runs(field.any(axis=0))) < 4:
            return False
    return True


def extend(gray, cells):
    if np.any((gray != 255) & (gray != 0)):
        return cells
    ink = (gray == 0).astype(np.uint8)
    grid = max((c["grid"] for c in cells),default=-1)+1
    for edges,top,end in tracks(ink):
        cols = [list(stripes(ink,l+2,r-2,top,end)) for l,r in zip(edges,edges[1:])]
        rows = [row for row in aligned_rows(cols,minimum=2)
                if sum(bool(b) for b in row) >= 3 or sparse(ink,edges,row)]
        if len(rows) < 3:
            continue
        # Rebind only an unambiguous prior box. Keep its original ink,
        # support and previous address; never add a colliding reading.
        used = set()
        pending = []
        for i,row in enumerate(rows):
            for j,box in enumerate(row):
                if not box:
                    continue
                x,y,r,b = box
                hits = [k for k,c in enumerate(cells) if
                        2*edges[j] <= sum(c["box"][::2]) < 2*edges[j+1]
                        and 2*y <= sum(c["box"][1::2]) < 2*b]
                if not hits:
                    pending.append(dict(grid=grid,row=i,column=j,box=box,vision=[],
                                        supported=False,literal=None,bitonal=True))
                elif len(hits)==1 and hits[0] not in used:
                    k = hits[0]
                    c = cells[k]
                    used.add(k)
                    pending.append(dict(c,previous=[c["grid"],c["row"],c["column"]],
                                        grid=grid,row=i,column=j))
        cells = [c for k,c in enumerate(cells) if k not in used]+pending
        grid += 1
    return cells
