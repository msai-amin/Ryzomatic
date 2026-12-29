"""Inspect punctuation on separately acquired print, never inferred ink."""

import cv2
import numpy as np

from figure_evidence import alternative_point
from local_digits import period


def weak_point(gray):
    """Reason to request a new scan, not a positive reading of a comma."""
    point = period(gray) or alternative_point(gray)
    if not point:
        return "missing"
    l,r = point
    ink = gray<64
    _,y,w,h = cv2.boundingRect(ink[:,l:r].astype(np.uint8))
    if min(w,h)<2:
        return "thin"
    ends = [np.flatnonzero(s.any(axis=1)) for s in (ink[:,:l],ink[:,r:])]
    if not all(len(e) for e in ends):
        return "missing"
    if any(y+h-1>e[-1] for e in ends):
        return "low"


def phase_veto(gray,frames):
    """Nine registered grayscale exposures at known third-pixel offsets."""
    if len(frames)!=9 or len({f.shape for f in frames})!=1 or any(
            f.ndim!=2 or f.dtype!=np.uint8 for f in frames):
        raise ValueError("Incomplete or incompatible scan burst")
    stack = np.stack(frames)
    if len({frame.tobytes() for frame in frames})!=9:
        return "unknown"
    # Interleave measurements first. Interpolation only sets the working
    # scale for the existing component geometry, not extra observations.
    _,h,w = stack.shape
    grid = stack.reshape(3,3,h,w).transpose(2,0,3,1).reshape(3*h,3*w)
    if leading_dash(grid):
        return "sign"
    view = cv2.resize(grid,None,fx=4,fy=4,interpolation=cv2.INTER_CUBIC)
    return recheck_mark(gray,view)


def leading_dash(gray):
    # A minus can fuse with a narrow first digit at mid-contrast. Require
    # the same detached, filled horizontal stroke at two darker cuts.
    boxes = []
    for cut in (95,110):
        ink = (gray<cut).astype(np.uint8)
        x,y,_,h = cv2.boundingRect(ink)
        if h<10:
            return False
        components = cv2.connectedComponentsWithStats(ink)[2][1:].tolist()
        marks = [(l,l+w) for l,t,w,d,n in components
                 if l==x and .2*h<=w<=.65*h and w>=2*d and n>=.7*w*d
                 and .3*h<=t+d/2-y<=.8*h and ink[:,:l+w+1].sum()==n]
        if len(marks)!=1:
            return False
        boxes.append(marks[0])
    return max(abs(a-b) for a,b in zip(*boxes,strict=True))<=1


def recheck_mark(low,fine):
    initial = punctuation(low,fine)
    return punctuation(low,fine,track=True) if initial=="unknown" else initial


def separator_crop(low,fine,*,track=False):
    point = period(low) or alternative_point(low)
    if not point:
        return
    # Register by the full foreground extent, not the recognized digits.
    a,_,span,_ = cv2.boundingRect((low<145).astype(np.uint8))
    if not span:
        return
    fraction = ((point[0]+point[1])/2-a)/span
    mask = fine<145
    x,y,w,h = cv2.boundingRect(mask.astype(np.uint8))
    if h<32 or h<1.8*len(low):
        return
    center = x+fraction*w
    components = cv2.connectedComponentsWithStats(mask.astype(np.uint8))[2][1:]
    # A top bar can overhang the separator without touching it. The
    # entire component must fit below the cut, not just its bottom.
    start = int(y+.45*h) if track else 0
    marks = [(l,l+width) for l,t,width,height,n in components.tolist()
             if .055*h<=width<=.40*h and .06*h<=height<=.45*h and t>=y+.45*h
             and abs(l+width/2-center)<=.16*h and mask[start:,l:l+width].sum()==n]
    if len(marks)!=1:
        return
    return marks[0]


def punctuation(low,fine,*,track=False):
    bounds = separator_crop(low,fine,track=track)
    if not bounds:
        return "unknown"
    decisions = []
    for level in (110,145,170):
        ink = fine<level
        x,z = bounds
        if track:
            # At a lighter cut, interpolation can extend the same tail
            # outside the original box and into the baseline measurement.
            _,labels,stats,_ = cv2.connectedComponentsWithStats(ink.astype(np.uint8))
            _,y,_,h = cv2.boundingRect(ink.astype(np.uint8))
            start = int(y+.45*h)
            marks = np.unique(labels[start:,x:z])
            marks = marks[marks!=0]
            if len(marks)!=1:
                return "unknown"
            left,top,width,height,area = stats[marks[0]].tolist()
            right = left+width
            if (left<x-2 or right>z+2 or ink[start:,left:right].sum()!=area
                    or ink[start:,left-1:left].any() or ink[start:,right:right+1].any()):
                return "unknown"
            x,z = left,right
        else:
            _,top,width,height = cv2.boundingRect(ink[:,x:z].astype(np.uint8))
        sides = [np.flatnonzero(v.any(axis=1)) for v in (ink[:,:x],ink[:,z:])]
        if not width or not all(len(rows) for rows in sides):
            return "unknown"
        baseline = max(rows[-1] for rows in sides)+1
        depth = top+height-baseline
        if depth>=3 and height>=1.25*width:
            decisions.append("tail")
        elif depth<=2 and .70<=width/height<=1.45:
            decisions.append("point")
        else:
            return "unknown"
    return decisions[0] if len(set(decisions))==1 else "unknown"
