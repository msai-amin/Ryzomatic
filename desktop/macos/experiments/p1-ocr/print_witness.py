"""Inspect punctuation on separately acquired print, never inferred ink."""

import cv2
import numpy as np

from figure_evidence import alternative_point
from local_digits import period


def separator_crop(low,fine):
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
    marks = [(l,l+width) for l,t,width,height,n in components.tolist()
             if .055*h<=width<=.40*h and .06*h<=height<=.45*h and t>=y+.45*h
             and abs(l+width/2-center)<=.16*h and mask[:,l:l+width].sum()==n]
    if len(marks)!=1:
        return
    return marks[0]


def punctuation(low,fine):
    bounds = separator_crop(low,fine)
    if not bounds:
        return "unknown"
    x,z = bounds
    decisions = []
    for level in (110,145,170):
        ink = fine<level
        sides = [np.flatnonzero(v.any(axis=1)) for v in (ink[:,:x],ink[:,z:])]
        _,top,width,height = cv2.boundingRect(ink[:,x:z].astype(np.uint8))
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
