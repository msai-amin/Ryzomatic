"""Unverified competing proposals from primary pixels only."""

import json
import re

import cv2
import numpy as np

from ink_fit import atlases, compare, select, uncertain
from lattice_review import strips
from paired_gate import digest, score
from paired_refine import OUT, probe, review, sheet
from paired_witness import RECORD, observations
from third_reader import collect


def competing(value,whole,short,evidence):
    # Never synthesize a point or splice groups. Only show an already
    # observed complete competing decimal, with the original beside it.
    if (not re.fullmatch(r"[0-9]+[.,][0-9]{3}",value or "")
            or not re.fullmatch(r"[0-9]+\.[0-9]{3}",whole or "")
            or len(short)!=2 or evidence["mark"]!="point"):
        return
    left,fraction = whole.split(".")
    if left!=value[:-4] or value[-3:]==fraction:
        return
    if not all(r["text"]==fraction and len(r["scores"])==3 and min(r["scores"])>=.8
               for r in short):
        return
    if any(t and t.endswith("."+fraction) for t in evidence["vision"]):
        return whole


def propose(c,previous,record,image,large,short,evidence,fonts):
    value = previous["proposal"]
    groups = [v[1] for v in previous["groups"]]
    choice = competing(value,c.get("coarse",{}).get("text"),short,evidence)
    runs = []
    if not choice and uncertain(groups) and re.fullmatch(r"[0-9]+\.[0-9]{3}",value or ""):
        pair = strips(np.asarray(image.crop(record["local"])),np.asarray(large.crop(record["rect"])))
        if not pair:
            raise ValueError("Missing measured separator")
        right = pair[1]
        right = right[(right<150).any(1)][:,(right<150).any(0)]
        runs = [compare(fonts,right,value[-3:],seed,n) for seed,n in ((90126,4000),(251707,12000))]
        alt = select(value[-3:],groups,runs)
        if alt:
            choice = value[:-3]+alt
    return dict(previous=value,proposal=choice or value,fit=runs,short=short,
                punctuation_conflict=bool(value and "," in value))


def main():
    from synthetic_digits import WEIGHTS
    cv2.setNumThreads(1)
    paper,_,size,before,cells,evidence,previous,image,large = probe()
    witnesses = observations()
    fractions = {tuple(r["inputs"]["box"]):r["reads"] for r in collect("fractions")}
    full = {tuple(r["inputs"]["box"]):r["reads"] for r in collect("primary")}
    if full.keys()!=witnesses.keys() or fractions.keys()!=witnesses.keys():
        raise ValueError("Mismatched independent crops")
    fonts = atlases()
    trials = {}
    for c in cells:
        key = tuple(c["box"])
        if not c["supported"]:
            trials[key] = propose(c,previous[key],witnesses[key],image,large,
                                  fractions[key],evidence[key],fonts)
    # Only now load earlier outcomes and score. The independent intact
    # reads never vote for a draft or alter the source verification gate.
    baseline = json.loads((OUT/"paired-review.json").read_bytes())
    if (not baseline["review_only"] or baseline["source"]!=paper["sha256"]
            or baseline["witness"]!=digest(RECORD) or any(
                digest(WEIGHTS/(name+".pt"))!=sha for name,sha in baseline["weights"].items())):
        raise ValueError("Changed previous trial")
    result = score(paper,size,before,cells)
    report = review(result,trials,evidence,baseline,prior_field="proposal")
    intact = []
    for s in result["slots"]:
        if s["result"]=="blank":
            continue
        cell, = s["cells"]
        values = [r["text"].replace(". ",".") for r in full[tuple(cell["box"])]]
        intact.append(dict(row=s["row"],column=s["column"],values=values,
                           matches=values.count(s["expected"])))
    if len(intact)!=len(full):
        raise ValueError("Missing slots in independent pass")
    report.update(review_only=True,source=paper["sha256"],intact=intact)
    (OUT/"challenge.json").write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
    (OUT/"challenge.md").write_text(sheet(report))
    print(report["counts"],"draft pairs",sum(p["complete_draft"] for p in report["pairs"]),
          "verified pairs",sum(p["verified"] for p in report["pairs"]),
          "intact matches (1+, all)",sum(r["matches"]>0 for r in intact),
          sum(r["matches"]==3 for r in intact))
    if (len(report["pairs"])!=11 or report["counts"]["lost"] or
            not all(p["verified"] for p in report["pairs"])):
        raise SystemExit("Unverified primary pairs or lost drafts")


if __name__=="__main__":
    main()
