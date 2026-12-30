"""Contextual review only for the supplied micrometre / inverse cm columns."""

from collections import Counter
import json
import re

from dense_confirmation import PAPERS
from mark_recheck import parse
from whole_marks import candidates, optical, OUT


def consistent(wavelength,wavenumber):
    # Printed precision: +/-0.0005 micrometre and +/-0.5 inverse cm.
    # Integer arithmetic after scaling both intervals by twice their units.
    if not re.fullmatch(r"[1-9]\.[0-9]{3}",wavelength or ""):
        return False
    if not re.fullmatch(r"[1-9],[0-9]{3}",wavenumber or ""):
        return False
    x = 2*int(wavelength.replace(".",""))
    y = 2*int(wavenumber.replace(",",""))
    return (x-1)*(y-1)<=40_000_000<=(x+1)*(y+1)


def suggest(left,right,witness):
    if left["box"][1::2]!=right["box"][1::2] or left["box"][2]>=right["box"][0]:
        raise ValueError("Displaced spectral row")
    if len(left["reads"])!=2 or len(right["reads"])!=2:
        raise ValueError("Missing paired view")
    a,b = map(parse,left["reads"])
    readings = list(map(parse,right["reads"]))
    if not a or a!=b or not all(readings):
        return
    if len({re.sub("[.,]","",s) for s in readings})!=1:
        return
    # Confirm an observed comma, never generate a number by division.
    for words in witness:
        text = optical(words)
        if not re.fullmatch(r"[1-9], *[0-9]{3}",text or ""):
            continue
        value = text.replace(" ","")
        if value in readings and consistent(a,value):
            return value


def main():
    paper = PAPERS[0]
    report = json.loads((OUT/"dense-confirmation.json").read_bytes())["reports"][0]
    first,last = report["initial"],report["final"]
    stored = json.loads((OUT/"whole-marks.json").read_bytes())["records"]
    stats = Counter()
    proposals = []
    for meta,_ in candidates(paper,first,last):
        i = meta["index"]
        if i%2!=1 or last["records"][i-1]["value"]!="point":
            raise ValueError("Expected a registered wavelength")
        r, = [v for v in stored if all(v[k]==val for k,val in meta.items())]
        left,right = first["records"][i-1:i+1]
        value = suggest(left,right,r["words"])
        proposals.append(dict(index=i,box=right["box"],value=value))
        stats["confirmed"] += bool(value)
        # Negative controls: same measurements, wrong left column value.
        for j in range(0,len(first["records"]),2):
            if j==i-1:
                continue
            wrong = dict(left,reads=first["records"][j]["reads"])
            stats["controls"] += 1
            stats["false"] += bool(suggest(wrong,right,r["words"]))
    print(stats,proposals)
    (OUT/"reciprocal.json").write_text(json.dumps(dict(
        review_only=True,source=paper["sha256"],counts=stats,proposals=proposals),indent=2)+"\n")
    if stats!=Counter(confirmed=2,controls=192):
        raise SystemExit("Unresolved contextual evidence")


if __name__=="__main__":
    main()
