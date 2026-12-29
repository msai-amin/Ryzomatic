"""Retain both typography suites; check additional fonts on independent seeds."""

import argparse
import json

import torch

from coarse_gate import RESULTS, evaluate, model
from digit_controls import examples
from figure_controls import FRESH, ORIGINAL, counts_for, trial
from figure_gate import REPORTS, models
from figure_styles import PROBE, TRAIN
from paired_gate import digest
from synthetic_digits import WEIGHTS, load


EXTRA = [("Supplemental/Courier New.ttf",34501),("Supplemental/Trebuchet MS.ttf",80194),
         ("Supplemental/DIN Alternate Bold.ttf",56198)]


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    args = cli.parse_args()
    torch.set_num_threads(3)
    RESULTS.mkdir(exist_ok=True)
    directory = RESULTS/"additional"
    directory.mkdir(exist_ok=True)
    keys = ("lines","groups")
    weights = {n:digest(WEIGHTS/(n+".pt")) for n in (*keys,"figure-lines","figure-groups")}
    baseline = {n:load(n) for n in keys} if args.run else None
    readers = models(args.run)
    network = model(args.run)
    reports = []
    for font,seed in EXTRA+ORIGINAL+FRESH:
        if font in TRAIN+PROBE:
            raise ValueError("Overlapping control face")
        extra = (font,seed) in EXTRA
        samples,image,inputs,_,prior,path,before = trial(
            font,seed,readers if extra else None,baseline if extra else None,weights,
            directory if extra else REPORTS)
        after = evaluate(RESULTS/path.name,inputs,image,before,prior,path,network)
        counts = counts_for(samples,before,after)
        previous = counts_for(samples,before,before)
        collisions = []
        list(examples(font,seed,collisions))
        print(font,seed,previous["exact"],"->",counts,flush=True)
        reports.append(dict(font=font,seed=seed,counts=counts,previous=previous,extra=extra,
                            comma_collisions=collisions))
    (RESULTS/"controls.json").write_text(json.dumps(dict(
        reports=reports,review_only=True),indent=2,allow_nan=False)+"\n")
    if any(not r["counts"]["exact"] or any(k.endswith("_wrong") for k in r["counts"])
           for r in reports):
        raise SystemExit("Unsafe or vacuous controls")


if __name__ == "__main__":
    main()
