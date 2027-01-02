"""Isolated text-figure checkpoint over the frozen paired and digit inputs."""

import argparse
import json

from PIL import Image

from artifacts import ROOT
from digit_gate import OUT, trials, write_audit
from figure_evidence import candidates, observe, retry
from figure_review import packet
from paired_gate import digest, score


REPORTS = ROOT/"figure-probes"


def verify_retained(baseline,report):
    # A matching total is insufficient: compare actual readings and
    # rectangles at the same coordinates, including paired row placement.
    if baseline["offsets"] != report["offsets"]:
        raise ValueError("Changed table alignment")
    for a,b in zip(baseline["slots"],report["slots"],strict=True):
        if (a["row"],a["column"]) != (b["row"],b["column"]):
            raise ValueError("Changed slot order")
        if a["result"] == "correct" and (b["result"] != "correct" or a["cells"] != b["cells"]):
            raise ValueError("Changed verified cell")
    for a,b in zip(baseline["pairs"],report["pairs"],strict=True):
        if (a["start"] != b["start"] or (a["placed"] and not b["placed"])
                or (a["exact"] and not b["exact"])):
            raise ValueError("Lost or moved pair")


def proposals(report):
    # Score drafts only *after* the verifier has finished, and only on
    # previously withheld numeric slots. Never count drafts as recoveries.
    reviewed = [s for s in report["slots"] if len(s["cells"]) == 1
                and s["expected"] not in ("-","?")
                and (not s["cells"][0]["supported"] or s["cells"][0].get("figure_verified"))]
    stats = {}
    for key in ("probe","figure_line","agreement","figure_agreement"):
        pairs = [(s["cells"][0].get(key),s["expected"]) for s in reviewed]
        exact = sum(actual == expected for actual,expected in pairs)
        stats[key] = dict(exact=exact,wrong=sum(bool(v) for v,_ in pairs)-exact,
                          absent=sum(not v for v,_ in pairs))
    return stats


def models(run):
    if run:
        import torch
        from figure_styles import reader
        torch.set_num_threads(3)
        return {"lines":reader(True),"groups":reader(False)}


def evidence(path,inputs,image,before,records,readers):
    if readers is not None:
        items = list(candidates(image,before))
        prior = {r["index"]:r for r in records}
        results = observe(items,prior,readers)
        path.write_text(json.dumps(dict(inputs=inputs,records=results),allow_nan=False)+"\n")
    saved = json.loads(path.read_bytes())
    if inputs != saved["inputs"]:
        raise ValueError("Changed figure experiment inputs")
    return retry(image,before,records,saved["records"])


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    cli.add_argument("--check",action="store_true")
    args = cli.parse_args()
    REPORTS.mkdir(exist_ok=True)
    names = ("groups","lines")
    weights = {n:digest(OUT/(n+".pt")) for n in names}
    new = {n:digest(OUT/("figure-"+n+".pt")) for n in names}
    readers = models(args.run)
    reports = []
    for paper,mode,png,size,original,before,path,prior in trials(weights):
        image = Image.open(png).convert("L")
        inputs = dict(raster=digest(png),baseline=digest(path),models=new,review_only=True)
        cells = evidence(REPORTS/path.name,inputs,image,before,prior,readers)
        if mode == "real":
            packet(image,cells,REPORTS/path.stem)
        report = score(paper,size,before,cells)
        verify_retained(score(paper,size,original,before),report)
        report.update(source=paper["sha256"],mode=mode,proposals=proposals(report))
        report["blocked"] |= report["regions"] != report["values"]
        reports.append(report)
        if mode == "real":
            write_audit(paper,report,REPORTS)
        print(path.name,report["previous"]["correct"],"->",report["counts"],"pairs",
              sum(p["exact"] for p in report["pairs"]),"/",len(report["pairs"]),
              "lost",report["lost"],"unsupported",report["unverifiable"],flush=True)
    blocked = any(r["blocked"] for r in reports)
    (REPORTS/"checkpoint.json").write_text(json.dumps(dict(
        models=new,baseline=weights,pages=reports,blocked=blocked,review_only=True),
        indent=2,allow_nan=False)+"\n")
    if args.check and blocked:
        raise SystemExit("Incomplete figure or paired evidence")


if __name__ == "__main__":
    main()
