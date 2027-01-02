"""Independent confirmation with the conflict detector frozen."""

import argparse
from collections import Counter
import json
from pathlib import Path

from mark_confirmation import holdout, whole_views
from mark_conflicts import replay
from mark_recheck import audit
from mark_spectra import SPECTRA
from paired_gate import digest, split
from physical_marks import MANIFEST, OUT, render
from tail_witness import FRESH, evaluate
from third_reader import recognizer


DATA = Path(__file__).with_name("mark-final.json")
PINS = {
    DATA.name: "4a4255ff1e5d27fdb09511e77782848e4dcee0fe2f0fcb0644d2319a566398b9",
    "mark_conflicts.py": "ab2df2e1a8615e79ae1921954be05a25900f317b1403320b4f578a15edd244e1",
    "mark_recheck.py": "63d60d49476bee8e5ec5554c68d687b27d724ece64f5584e651c800ecf6f6afb",
}


def final_papers():
    if any(digest(DATA.with_name(k))!=v for k,v in PINS.items()):
        raise ValueError("Changed test or detector")
    known = [p for group in split() for p in group]+holdout()+[FRESH,SPECTRA]
    seen = {p.get(k) for p in known+json.loads(MANIFEST.read_bytes())
            for k in ("sha256","reference_sha256")}
    papers = json.loads(DATA.read_bytes())
    for p in papers:
        if p["sha256"] in seen:
            raise ValueError("Overlapping test page")
        seen.add(p["sha256"])
    return papers


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    run = cli.parse_args().run
    infer = recognizer()
    reports = []
    total = Counter()
    for p in final_papers():
        if run:
            render(p,True)
        initial = evaluate(p,whole_views(infer))
        checked = audit(p,initial,infer)
        final = replay(p,initial,checked)
        total += final["counts"]
        print(p["page"],initial["development"],"->",final["counts"],flush=True)
        reports.append(dict(initial=initial,checked=checked,final=final))
    path = OUT/"final.json"
    data = dict(review_only=True,pins=PINS,counts=total,reports=reports)
    if run and not path.exists():
        path.write_text(json.dumps(data,allow_nan=False,indent=2)+"\n")
    if json.loads(path.read_bytes())!=data:
        raise ValueError("Non-reproducible holdout")
    if total!=Counter(point_point=142,integer_unknown=87,tail_tail=12):
        raise SystemExit("Incomplete or unsafe marks on new documents")


if __name__=="__main__":
    main()
