"""Measure separator descent relative to nearby numerals, without text votes."""
from collections import Counter
import json

import cv2
import numpy as np

from jpeg_marks import images, OUT, labels, PAPERS


def measure(tile,threshold):
    ink = (tile<threshold).astype(np.uint8)
    x,_,width,_ = cv2.boundingRect(ink)
    components = cv2.connectedComponentsWithStats(ink)[2][1:].tolist()
    # Fix the numeral baseline across thresholds; faint strokes break up
    # before a compact separator disappears.
    bodies = cv2.connectedComponentsWithStats((tile<185).astype(np.uint8))[2][1:].tolist()
    digits = [(t+h,h) for l,t,w,h,a in bodies if 26<=h<=42 and a>=90]
    if len(digits)<3:
        return None
    baseline,height = np.median(digits,axis=0)
    marks = [(t+h-baseline)/height for l,t,w,h,a in components
             if .14<(l+w/2-x)/width<.32 and 3<=w<=13 and 3<=h<=21
             and a>=12 and baseline-height*.35<t<baseline]
    return float(marks[0]) if len(marks)==1 else None


def classify(depths):
    if len(depths)==3 and None not in depths:
        if min(depths)>=.15:
            return "tail"
        if max(depths)<=.06 and min(depths)>=-.08:
            return "point"
    return "unknown"


def main():
    results = []
    for meta,tile in images(full=True):
        depths = [measure(tile,t) for t in (125,155,185)]
        results.append(dict(meta,depths=depths,shape=classify(depths)))
    if len(results)!=194:
        raise ValueError("Partial block")
    expected = labels(PAPERS[0]["regions"])
    controls = Counter()
    for i,(r,truth) in enumerate(zip(results,expected,strict=True)):
        if i in (183,193):
            print(i,r["shape"],r["depths"])
        else:
            controls[truth,r["shape"]] += 1
    print(controls)
    (OUT/"baseline-marks.json").write_text(json.dumps(dict(review_only=True,records=results)))


if __name__=="__main__":
    main()
