"""Cross-scan literal review; never infer the physical quantity from its mark."""
from collections import Counter
import json

from baseline_marks import classify, measure
from jpeg_marks import images
from microfilm import OUT, frame, shape, profile


def joint(a,b):
    return a if a==b and a in ("point","tail") else "unknown"


def compare():
    image = frame("sim0")
    tiles = {m["index"]:t for m,t in images(full=True)}
    idx = 86
    # Right-hand blocks, with the measured horizontal drift of the film.
    for top,n in [(759,12),(1339,14),(1997,12),(2590,16)]:
        for row in range(n):
            y = top+round(38.65*row)
            for start in (1700,1897):
                x = start+round((y-2590)*.0023)
                tile = image[y-15:y+18,x:x+90]
                depths = [measure(tiles[idx],t) for t in (125,155,185)]
                film = profile(tile)
                a,b = classify(depths),shape(film)
                yield dict(index=idx,box=[x,y-15,x+90,y+18],jpeg=depths,film=film,
                           jpeg_call=a,film_call=b,joint=joint(a,b))
                idx += 1


def main():
    rows = list(compare())
    if [r["index"] for r in rows]!=list(range(86,194)):
        raise ValueError("Incomplete right-hand blocks")
    controls = Counter()
    for r in rows:
        i = r["index"]
        if i in (183,193):
            print(r)
        else:
            controls[("point","tail")[i%2],r["joint"]] += 1
    print(controls)
    (OUT/"separator-review.json").write_text(json.dumps(dict(review_only=True,
        records=rows),indent=2,allow_nan=False))
    if any(a!=b and b!="unknown" for a,b in controls) or rows[-1]["joint"]=="unknown":
        raise SystemExit("Inconclusive literal evidence")


if __name__=="__main__":
    main()
