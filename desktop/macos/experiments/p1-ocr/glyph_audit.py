"""Inspect original mark pixels without a column-format or physical-unit prior."""

from collections import Counter
import json

import cv2
import numpy as np

from jpeg_marks import images
from dense_confirmation import PAPERS
from physical_marks import OUT, labels
from tail_witness import optical_mark


def glyph(tile):
    # In this block there is one integer digit before the separator.
    ink = (tile<160).astype(np.uint8)
    x,y,width,height = cv2.boundingRect(ink)
    found = []
    for l,t,w,h,area in cv2.connectedComponentsWithStats(ink)[2][1:].tolist():
        if (width and .14<(l+w/2-x)/width<.32 and t>y+.5*height
                and 3<w<14 and 3<h<22 and area>14):
            center = l+w//2
            crop = tile[t-4:t+20,center-10:center+10]
            if crop.shape==(24,20):
                found.append((255-crop,[l,t,w,h]))
    if len(found)==1:
        return found[0]
    return None


def compare(tile,donors):
    ranks = []
    for index,(sample,label) in donors.items():
        similarity = cv2.matchTemplate(tile,sample[2:-2,2:-2],cv2.TM_CCORR_NORMED)
        ranks.append((float(similarity.max()),index,label))
    ranks.sort(reverse=True)
    best = {key:max(v for v,_,label in ranks if label==key) for key in ("tail","point")}
    return dict(best=best,neighbors=ranks[:5])


def corroborate(result,whole):
    # A template can veto, not resolve, a conflicting intact read.
    if whole not in ("point","tail"):
        return "unknown"
    best = result["best"]
    rival = "tail" if whole=="point" else "point"
    if (best[whole]>=.97 and best[whole]-best[rival]>=.025
            and len(result["neighbors"])==5
            and all(label==whole for _,_,label in result["neighbors"])):
        return whole
    return "unknown"


def main():
    paper = PAPERS[0]
    report = json.loads((OUT/"dense-confirmation.json").read_bytes())["reports"][0]
    prior = report["final"]["records"]
    first = report["initial"]["records"]
    boundary = len(first)-2*paper["regions"][-1]["rows"]
    donors = {}
    results = []
    for meta,tile in images(full=True):
        i = meta["index"]
        if first[i]["box"]!=prior[i]["box"]:
            raise ValueError("Mismatched optical evidence")
        crop = glyph(tile)
        if i<boundary:
            label = optical_mark(first[i]["reads"])
            if crop and label and label==prior[i]["value"]:
                donors[i] = (crop[0],label)
            continue
        if not crop:
            raise ValueError("Incomplete target glyph")
        sample,rect = crop
        result = compare(sample,donors)
        value = corroborate(result,prior[i]["value"])
        results.append(dict(meta,glyph=rect,value=value,**result))
        if prior[i]["value"]=="unknown":
            print(i,rect,result["best"],[k for _,_,k in result["neighbors"]])
    counts = Counter(l+"_"+v["value"] for l,v in zip(labels(paper["regions"][-1:]),results,strict=True))
    print("Donors",Counter(k for _,k in donors.values()),counts)
    (OUT/"glyph-audit.json").write_text(json.dumps(dict(
        review_only=True,source=paper["sha256"],records=results),indent=2)+"\n")
    if counts!=Counter(point_point=16,tail_tail=16):
        raise SystemExit("Insufficient independent glyph evidence")


if __name__=="__main__":
    main()
