"""Compare single-raster decisions with an optional pre-sampling source."""

import argparse
from collections import Counter
import json

import numpy as np

from coarse_controls import EXTRA, FRESH, ORIGINAL
from coarse_gate import RESULTS, evaluate, model
from digit_controls import examples
from figure_controls import counts_for, trial
from figure_gate import REPORTS, models
from figure_styles import TRAIN, PROBE
from paired_gate import digest
from print_witness import punctuation
from synthetic_digits import WEIGHTS, load


CHECKS = [("Supplemental/DIN Alternate Bold.ttf",82319),
          ("Supplemental/GillSans.ttc",64295),
          ("Supplemental/Times New Roman Italic.ttf",47286)]
OUT = RESULTS.parent/"print-check"


def compare(samples,originals,before):
    stats = Counter()
    for (kind,text,low),fine,c in zip(samples,originals,before,strict=True):
        if not c["supported"]:
            continue
        state = punctuation(low,fine)
        # A positive source-tail observation vetoes a reading. Missing
        # extra evidence is never counted as a new verification.
        good = kind=="decimal" and c["literal"]==text
        stats["before" if good else "previous_wrong"] += 1
        if state=="tail":
            stats["lost" if good else "vetoed"] += 1
        else:
            stats["exact" if good else "wrong"] += 1
    return stats


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--fresh",action="store_true")
    cli.add_argument("--run",action="store_true")
    args = cli.parse_args()
    OUT.mkdir(exist_ok=True)
    run = args.run and args.fresh
    keys = ("lines","groups")
    weights = {n:digest(WEIGHTS/(n+".pt")) for n in (*keys,"figure-lines","figure-groups")}
    networks = models(run)
    coarse = model(run)
    baseline = {n:load(n) for n in keys} if run else None
    reports = []
    for font,seed in (CHECKS if args.fresh else ORIGINAL+FRESH+EXTRA):
        if font in TRAIN+PROBE:
            raise ValueError("Overlapping training font")
        directory = OUT if args.fresh else RESULTS/"additional" if (font,seed) in EXTRA else REPORTS
        samples,image,inputs,_,prior,path,cells = trial(font,seed,networks,baseline,weights,directory)
        record = OUT/("coarse-"+path.name) if args.fresh else RESULTS/path.name
        before = evaluate(record,inputs,image,cells,prior,path,coarse)
        originals = []
        replay = examples(font,seed,originals=originals)
        if not all(np.array_equal(a[2],b[2]) for a,b in zip(samples,replay,strict=True)):
            raise ValueError("Source capture altered low-resolution controls")
        counts = compare(samples,originals,before)
        print(font,seed,counts,flush=True)
        reports.append(dict(font=font,seed=seed,counts=counts,
                            baseline=counts_for(samples,cells,before)))
    name = "additional-controls.json" if args.fresh else "controls.json"
    (OUT/name).write_text(json.dumps(dict(
        source_required=True,reports=reports,review_only=True),indent=2)+"\n")
    if any(r["counts"]["wrong"] or r["counts"]["lost"] or not r["counts"]["exact"]
           for r in reports):
        raise SystemExit("Unsafe or incomplete print controls")


if __name__ == "__main__":
    main()
