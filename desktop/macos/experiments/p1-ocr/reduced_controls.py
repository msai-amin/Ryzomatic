"""Score low-only vetoes independently of the existing full-print experiment."""

import argparse
from collections import Counter
import json

import cv2
import numpy as np
import torch

from coarse_gate import RESULTS, evaluate, model
from digit_controls import examples
from figure_controls import trial
from figure_gate import REPORTS, models
from figure_styles import PROBE
from mark_risk import FACES, load as risk_model, score, window
from paired_gate import digest
from print_controls import ORIGINAL, FRESH, EXTRA, CHECKS, OUT, compare
from print_witness import alternative_point, period, phase_veto, recheck_mark, weak_point
from synthetic_digits import WEIGHTS, load


NEW = [("Supplemental/DIN Alternate Bold.ttf",30547),
       ("Supplemental/GillSans.ttc",62172),
       ("Supplemental/Impact.ttf",39061),
       ("Supplemental/Athelas.ttc",85912)]
HOLDOUT = [("Supplemental/DIN Alternate Bold.ttf",91374),
           ("Supplemental/GillSans.ttc",19327),
           ("Supplemental/Verdana.ttf",69401)]
CONFIRM = [("Supplemental/DIN Alternate Bold.ttf",37153),
           ("Supplemental/GillSans.ttc",29546),
           ("Supplemental/Trebuchet MS.ttf",84875)]
ROOT = OUT.parent/"reduced-check"


def acquire(fine,size):
    # Synthetic acquisition only: shift the physical print, not a sampled
    # image. Each detector exposure integrates at the original resolution.
    h,w = fine.shape
    for y in (-1,0,1):
        for x in (-1,0,1):
            m = np.array([[1,0,-x*w/(3*size[0])],[0,1,-y*h/(3*size[1])]])
            shifted = cv2.warpAffine(fine,m,(w,h),borderValue=255)
            yield cv2.resize(shifted,size,interpolation=cv2.INTER_AREA)


def rescan(samples,items,originals,sizes):
    counts = {k:Counter() for k in ("burst","positive","escalated")}
    for item in items:
        i = item["index"]
        frames = list(acquire(originals[i],sizes[i]))
        low = samples[i][2]
        state = phase_veto(low,frames)
        item["burst"] = state
        if state=="unknown":
            item["fallback"] = recheck_mark(low,originals[i])
        counts["burst"][state] += 1
        for method,keep in (("burst",state not in ("tail","sign")),("positive",state=="point"),
                            ("escalated",item.get("fallback",state)=="point")):
            if keep:
                counts[method]["exact" if item["correct"] else "wrong"] += 1
            else:
                counts[method]["lost" if item["correct"] else "vetoed"] += 1
    return counts


def risks(images,reader):
    guesses = {}
    for i,g in enumerate(images):
        point = period(g) or alternative_point(g)
        if point:
            guesses[i] = window(g,point)
    scores = dict(zip(guesses,score(reader,list(guesses.values())),strict=True))
    return [dict(geometry=weak_point(g),classifier=("period","comma","collision")[
        int(np.argmax(scores[i]))] if i in scores else "missing") for i,g in enumerate(images)]


def count(samples,cells,reader):
    accepted = [i for i,c in enumerate(cells) if c["supported"]]
    results = risks([samples[i][2] for i in accepted],reader)
    totals = {name:Counter() for name in ("geometry","classifier")}
    for i,result in zip(accepted,results,strict=True):
        kind,text,_ = samples[i]
        good = kind=="decimal" and cells[i]["literal"]==text
        for method,reason in result.items():
            if reason in (None,"period"):
                totals[method]["exact" if good else "wrong"] += 1
            else:
                totals[method]["lost" if good else "vetoed"] += 1
        result.update(index=i,kind=kind,correct=good)
    return totals,results


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true",help="Capture only the selected new sheets")
    stage = cli.add_mutually_exclusive_group()
    stage.add_argument("--holdout",action="store_true",help="Use separate burst validation seeds")
    stage.add_argument("--confirm",action="store_true",help="Use post-tracking validation seeds")
    args = cli.parse_args()
    ROOT.mkdir(exist_ok=True)
    torch.set_num_threads(3)
    keys = ("lines","groups")
    weights = {n:digest(WEIGHTS/(n+".pt")) for n in (*keys,"figure-lines","figure-groups")}
    networks = models(args.run)
    coarse = model(args.run)
    baseline = {n:load(n) for n in keys} if args.run else None
    reader = risk_model()
    reports = []
    sheets = CONFIRM if args.confirm else HOLDOUT if args.holdout else NEW+ORIGINAL+FRESH+EXTRA+CHECKS
    for font,seed in sheets:
        key = font,seed
        if font in FACES+PROBE:
            raise ValueError("Control font was used in training")
        new = key in NEW+HOLDOUT+CONFIRM
        directory = ROOT if new else OUT if key in CHECKS else (
            RESULTS/"additional" if key in EXTRA else REPORTS)
        samples,image,inputs,_,prior,path,cells = trial(
            font,seed,networks if new else None,baseline if new else None,weights,directory)
        record = directory/("coarse-"+path.name) if new or key in CHECKS else RESULTS/path.name
        before = evaluate(record,inputs,image,cells,prior,path,coarse if new else None)
        counts,items = count(samples,before,reader)
        # The positive source-tail veto and collision audit are comparators
        # only. Neither image enters the low-only decisions above.
        originals,collisions,sizes = [],[],[]
        replay = examples(font,seed,collisions,originals,sizes)
        if not all(np.array_equal(a[2],b[2]) for a,b in zip(samples,replay,strict=True)):
            raise ValueError("Control drift")
        counts["source"] = compare(samples,originals,before)
        counts.update(rescan(samples,items,originals,sizes))
        reports.append(dict(font=font,seed=seed,new=new,counts=counts,items=items,
                            comma_collisions=collisions,inputs=inputs))
        print(font,seed,counts,flush=True)
    name = "confirm.json" if args.confirm else "holdout.json" if args.holdout else "controls.json"
    (ROOT/name).write_text(json.dumps(dict(
        review_only=True,weights=digest(WEIGHTS/"mark-risk.pt"),reports=reports),indent=2)+"\n")
    failed = []
    for name in reports[0]["counts"]:
        totals = sum((r["counts"][name] for r in reports),Counter())
        print(name,totals)
        if totals["lost"] or totals["wrong"] or any(not r["counts"][name]["exact"] for r in reports):
            failed.append(name)
    if failed:
        raise SystemExit("Unsafe, lossy or vacuous: "+", ".join(failed))


if __name__=="__main__":
    main()
