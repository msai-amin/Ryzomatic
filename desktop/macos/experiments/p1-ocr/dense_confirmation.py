"""New physical papers after freezing the multi-contrast retry."""

import argparse
from collections import Counter
import json
from pathlib import Path

from mark_confirmation import holdout, whole_views
from mark_conflicts import arbitrate
from mark_final import final_papers
from mark_recheck import recheck
from mark_rescue import review
from mark_spectra import SPECTRA
from paired_gate import digest, split
from physical_marks import MANIFEST, OUT, labels, render, tiles
from tail_witness import FRESH, evaluate
from third_reader import recognizer


def bands():
    for columns,groups in [
        ([[94,132],[148,196]],[(188,266,6),(316,417,8),(483,575,7),
                               (625,740,9),(805,969,13)]),
        ([[480,519],[535,582]],[(188,341,12),(375,555,14),(588,745,12),(782,986,16)])
    ]:
        for t,b,n in groups:
            yield dict(columns=columns,y=[t,b],rows=n,marks=[".",","])


PAPERS = [
    dict(source="https://nvlpubs.nist.gov/nistpubs/jres/43/jresv43n1p37_A1b.pdf",
         sha256="e04885e76a58b3b636a866fe0f8d7645153bdf74b0d288a6c3d48f11f223e1cf",
         page=3,regions=list(bands())),
    dict(source="https://nvlpubs.nist.gov/nistpubs/jres/46/jresv46n1p38_A1b.pdf",
         sha256="54d43d938629b8f70a3d2d3cfe19f9fa3c67922717bad10956a4450b9339f604",
         page=4,regions=[dict(columns=[[434,468],[475,512]],y=[619,802],
                              rows=18,marks=[".",","*17+"-"])])]


def trace(p,initial,infer):
    # The older audits abort on the first loss. Measure the whole page,
    # then fail the same gate after recording every displacement or loss.
    gray,raster = render(p,False)
    records = []
    for (box,tile),r in zip(tiles(gray,p["regions"]),initial["records"],strict=True):
        if r["box"]!=box:
            raise ValueError("Moved cell")
        checked,extra = recheck(tile,r["followup"],r["reads"],infer)
        value = arbitrate(tile,checked,r["reads"])
        records.append(dict(box=box,checked=checked,extra=extra,value=value))
    counts = Counter()
    losses = []
    for i,(label,a,b) in enumerate(zip(labels(p["regions"]),initial["records"],records,strict=True)):
        counts[label+"_"+b["value"]] += 1
        if label in (a["followup"],b["checked"]) and b["value"]!=label:
            losses.append(i)
    return dict(source=p["sha256"],raster=raster,records=records,counts=counts,losses=losses)


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    run = cli.parse_args().run
    if digest(Path(__file__).with_name("mark_rescue.py"))!=(
            "b0e2d858aa0e19841bff7442164e33df357ebdbfe3aefe20be9512cd78006b30"):
        raise ValueError("Changed detector")
    previous = [p for group in split() for p in group]+holdout()+final_papers()+[FRESH,SPECTRA]
    seen = {p.get(k) for p in previous+json.loads(MANIFEST.read_bytes())
            for k in ("sha256","reference_sha256")}
    reports = []
    total = Counter()
    infer = recognizer()
    for p in PAPERS:
        if p["sha256"] in seen:
            raise ValueError("Repeated source")
        seen.add(p["sha256"])
        if run:
            render(p,True)
        initial = evaluate(p,whole_views(infer))
        base = trace(p,initial,infer)
        final = review(p,initial,base,infer)
        print(p["page"],base["counts"],"->",final["counts"],"lost",base["losses"],flush=True)
        total += final["counts"]
        reports.append(dict(initial=initial,prior=base,final=final))
    data = dict(review_only=True,counts=total,reports=reports)
    path = OUT/"dense-confirmation.json"
    if run and not path.exists():
        path.write_text(json.dumps(data,indent=2,allow_nan=False)+"\n")
    if json.loads(path.read_bytes())!=data:
        raise ValueError("Changed dense table replay")
    if (total!=Counter(point_point=115,tail_tail=114,integer_unknown=1)
            or any(r["prior"]["losses"] for r in reports)):
        raise SystemExit("Incomplete dense tables")


if __name__=="__main__":
    main()
