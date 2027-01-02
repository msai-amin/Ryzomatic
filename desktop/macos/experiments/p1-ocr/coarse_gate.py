"""Independent replay of the degraded-print experiment on primary rasters."""

import argparse
import json
from collections import Counter

from PIL import Image

from artifacts import ROOT
from coarse_evidence import observe, replay
from digit_gate import OUT, trials, write_audit
from figure_gate import REPORTS, evidence, verify_retained
from paired_gate import digest, score


RESULTS = ROOT/"coarse-check"


def evaluate(path,inputs,image,before,prior,figure_path,reader):
    inputs = dict(inputs,figure=digest(figure_path),weights=digest(OUT/"coarse.pt"),
                  review_only=True)
    if reader is not None:
        records = observe(image,before,reader)
        path.write_text(json.dumps(dict(inputs=inputs,records=records),allow_nan=False)+"\n")
    saved = json.loads(path.read_bytes())
    if saved["inputs"]!=inputs:
        raise ValueError("Changed coarse inputs")
    figures = json.loads(figure_path.read_bytes())["records"]
    return replay(image,before,prior,figures,saved["records"])


def model(run):
    if run:
        import torch
        from coarse_digits import reader
        torch.set_num_threads(3)
        return reader()


def coarse_trials(reader=None):
    weights = {n:digest(OUT/(n+".pt")) for n in ("groups","lines")}
    new = {n:digest(OUT/("figure-"+n+".pt")) for n in weights}
    for paper,mode,png,size,_,base,path,prior in trials(weights):
        image = Image.open(png).convert("L")
        inputs = dict(raster=digest(png),baseline=digest(path),models=new,review_only=True)
        previous = REPORTS/path.name
        before = evidence(previous,inputs,image,base,prior,None)
        cells = evaluate(RESULTS/path.name,inputs,image,before,prior,previous,reader)
        yield paper,mode,png,size,before,cells


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    RESULTS.mkdir(exist_ok=True)
    reports = []
    for paper,mode,png,size,before,cells in coarse_trials(model(args.run)):
        report = score(paper,size,before,cells)
        verify_retained(score(paper,size,base,before),report)
        report["blocked"] |= report["regions"]!=report["values"]
        drafts = Counter()
        for slot in report["slots"]:
            if len(slot["cells"])!=1 or slot["expected"] in ("-","?"):
                continue
            proposal = slot["cells"][0].get("coarse")
            if proposal:
                drafts["exact" if proposal["text"]==slot["expected"] else "wrong"] += 1
        report.update(source=paper["sha256"],mode=mode,drafts=drafts)
        reports.append(report)
        if mode=="real":
            write_audit(paper,report,RESULTS)
        print(path.name,report["previous"]["correct"],"->",report["counts"],
              "pairs",sum(p["exact"] for p in report["pairs"]),"/",len(report["pairs"]),
              "coarse drafts",drafts,flush=True)
    blocked = any(r["blocked"] for r in reports)
    (RESULTS/"checkpoint.json").write_text(json.dumps(dict(
        pages=reports,blocked=blocked,review_only=True),indent=2,allow_nan=False)+"\n")
    if args.check and blocked:
        raise SystemExit("Incomplete degraded-print or paired evidence")


if __name__ == "__main__":
    main()
