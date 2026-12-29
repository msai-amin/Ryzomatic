"""Paired baseline/retry checks on unseen typefaces and negative controls."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path

import torch

from digit_controls import FONTS, contact_sheet, examples
from digit_evidence import evaluate
from figure_gate import REPORTS, evidence, models
from figure_styles import PROBE, TRAIN
from paired_gate import digest
from synthetic_digits import WEIGHTS, load


ORIGINAL = [(font,seed) for seed in (12037,95312) for font in FONTS]
FRESH = list(zip((*FONTS,"Supplemental/Rockwell.ttc","Supplemental/Verdana.ttf"),
                 (31309,48723,62841,91183),strict=True))


def trial(font,seed,readers,baseline,weights,directory=REPORTS):
    samples = list(examples(font,seed))
    image,cells = contact_sheet(samples)
    name = Path(font).stem+"-"+str(seed)
    inputs = dict(image=hashlib.sha256(image.tobytes()).hexdigest(),
                  font=font,seed=seed,models=weights,review_only=True)
    if (font,seed) in ORIGINAL:
        saved = json.loads((WEIGHTS/"type-controls.json").read_bytes())
        source, = [r for r in saved["reports"] if (r["font"],r["seed"]) == (font,seed)]
        prior = source["records"]
    else:
        path = directory/(name+"-baseline.json")
        if baseline:
            _,prior = evaluate(image,cells,readers=baseline)
            path.write_text(json.dumps(dict(inputs=inputs,records=prior),allow_nan=False)+"\n")
        saved = json.loads(path.read_bytes())
        if saved["inputs"] != inputs:
            raise ValueError("Changed type control inputs")
        prior = saved["records"]
    before,_ = evaluate(image,cells,evidence=prior)
    inputs["prior"] = hashlib.sha256(json.dumps(prior,sort_keys=True).encode()).hexdigest()
    path = directory/(name+".json")
    cells = evidence(path,inputs,image,before,prior,readers)
    return samples,image,inputs,before,prior,path,cells


def counts_for(samples,before,cells):
    counts = Counter()
    for (kind,truth,_),a,b in zip(samples,before,cells,strict=True):
        if a["supported"]:
            counts["previous"] += 1
            if not b["supported"] or b["literal"] != a["literal"]:
                raise ValueError("Lost a baseline reading")
        if not b["supported"]:
            counts[kind+"_withheld"] += 1
        elif kind == "decimal" and truth == b["literal"]:
            counts["exact"] += 1
        else:
            counts[kind+"_wrong"] += 1
    return counts


def check(font,seed,readers,baseline,weights):
    samples,_,_,before,_,_,cells = trial(font,seed,readers,baseline,weights)
    counts = counts_for(samples,before,cells)
    print(font,seed,counts,flush=True)
    return dict(font=font,seed=seed,counts=counts)


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--fresh",action="store_true")
    args = cli.parse_args()
    if any(font in TRAIN+PROBE for font,_ in ORIGINAL+FRESH):
        raise ValueError("A control typeface was used in training or model selection")
    torch.set_num_threads(3)
    REPORTS.mkdir(exist_ok=True)
    readers = models(args.run)
    names = ("groups","lines")
    weights = {n:digest(WEIGHTS/(n+".pt")) for n in (*names,"figure-lines","figure-groups")}
    baseline = {k:load(k) for k in names} if args.run and args.fresh else None
    reports = [check(font,seed,readers,baseline,weights)
               for font,seed in (FRESH if args.fresh else ORIGINAL)]
    path = REPORTS/("fresh-controls.json" if args.fresh else "type-controls.json")
    path.write_text(json.dumps(dict(reports=reports,review_only=True),indent=2)+"\n")
    if any(not r["counts"]["exact"] or any(k.endswith("_wrong") for k in r["counts"])
           for r in reports):
        raise SystemExit("Unsafe or vacuous type control")


if __name__ == "__main__":
    main()
