"""Audit proposed, agreed and independently supported decimals separately."""

import argparse
import json
from collections import Counter
from pathlib import Path

from PIL import Image

from artifacts import ROOT
from digit_evidence import evaluate
from paired_gate import digest, pages, score


OUT = ROOT/"digit-probes"


def audit(report):
    results = {key:Counter() for key in ("probe","agreement","decoded")}
    for slot in report["slots"]:
        if len(slot["cells"]) != 1 or slot["expected"] in ("-","?"):
            continue
        cell = slot["cells"][0]
        for key,counts in results.items():
            if cell.get(key):
                value = cell["literal"] if key == "decoded" else cell[key]
                counts["exact" if value == slot["expected"] else "wrong"] += 1
    return results


def write_audit(paper,report,out=OUT):
    # Output only: reference values never enter the recognition path.
    lines = ["# "+Path(paper["source"]).name+" / page "+str(paper["page"]),
             "",paper["table"],"",
             "Review only. Positions are one-based. The reference is not an OCR result.",
             "A dash is excluded. An empty verified column means withheld.","",
             "| Row | Column | Reference | Verified | Reason |",
             "| ---: | ---: | ---: | ---: | --- |"]
    for slot in report["slots"]:
        if slot["expected"] == "-":
            continue
        verified = ""
        reason = slot["result"]
        if len(slot["cells"]) == 1:
            cell = slot["cells"][0]
            if slot["result"] == "correct" and len(report["offsets"]) == 1:
                verified = cell["literal"]
                reason = cell.get("reason","Prior support")
            elif slot["result"] == "missing":
                reason = cell.get("reason","No stable decimal region")
        lines.append("| {} | {} | {} | {} | {} |".format(
            slot["row"]+1,slot["column"]+1,slot["expected"],verified,reason))
    (out/(Path(paper["source"]).stem+"-audit.md")).write_text("\n".join(lines)+"\n")


def trials(weights,run=False):
    names = ("groups","lines")
    readers = None
    if run:
        import torch
        from synthetic_digits import load
        torch.set_num_threads(3)
        readers = {n:load(n) for n in names}
    for paper,mode,_,png,size,_,before in pages():
        record = OUT/(mode+"-"+png.stem+".json")
        inputs = dict(raster=digest(png),models=weights,review_only=True)
        image = Image.open(png).convert("L")
        if run:
            _,evidence = evaluate(image,before,readers=readers)
            record.write_text(json.dumps(dict(inputs=inputs,records=evidence),allow_nan=False)+"\n")
        trial = json.loads(record.read_bytes())
        if inputs != trial["inputs"]:
            raise ValueError("Changed image or model")
        cells,_ = evaluate(image,before,evidence=trial["records"])
        yield paper,mode,png,size,before,cells,record,trial["records"]


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    weights = {n:digest(OUT/(n+".pt")) for n in ("groups","lines")}
    results = []
    for paper,mode,png,size,before,cells,_,_ in trials(weights,args.run):
        r = score(paper,size,before,cells)
        r.update(audit=audit(r),source=paper["sha256"],mode=mode)
        if mode == "real":
            write_audit(paper,r)
        results.append(r)
        print(png.stem,mode,r["counts"],"regions",r["regions"],"pairs",
              sum(p["exact"] for p in r["pairs"]),"/",len(r["pairs"]),
              "gained",r["gained"],"lost",r["lost"],"unverifiable",r["unverifiable"],flush=True)
    blocked = any(r["blocked"] for r in results)
    (OUT/"checkpoint.json").write_text(json.dumps(dict(
        models=weights,pages=results,blocked=blocked,review_only=True),indent=2,allow_nan=False)+"\n")
    if args.check and blocked:
        raise SystemExit("Incomplete verified numeric evidence")


if __name__ == "__main__":
    main()
