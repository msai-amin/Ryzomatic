"""Unseen comma and integer controls after the single-scale conflict veto."""

import argparse
import json
from collections import Counter
from pathlib import Path

from mark_confirmation import holdout, whole_views
from mark_recheck import audit
from paired_gate import digest, split
from physical_marks import MANIFEST, OUT, render
from tail_witness import FRESH, evaluate
from third_reader import recognizer


SPECTRA = dict(
    source="https://nvlpubs.nist.gov/nistpubs/jres/44/jresv44n5p521_A1b.pdf",
    sha256="1d9dda116abe01b599fd6cec8961ea7050e7fdbf85c0aba3c0d75eebdfbe2916",
    page=5,regions=[
        dict(y=[145,260],columns=[[89,125],[188,224]],rows=9,marks=["-,,,,,,,,"]*2),
        dict(y=[145,245],columns=[[236,272],[326,362]],rows=8,marks=[",",","]),
        dict(y=[415,551],columns=[[461,498]],rows=11,marks=["-----,,,,,,"]),
        dict(y=[452,551],columns=[[564,602]],rows=8,marks=["--,,,,,,"]),
        dict(y=[415,566],columns=[[612,649],[720,755]],rows=12,marks=[",",","])])


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--run",action="store_true")
    args = cli.parse_args()
    prior = [p for group in split() for p in group]+holdout()+[FRESH]+json.loads(MANIFEST.read_bytes())
    if any(SPECTRA["sha256"] in (p["sha256"],p.get("reference_sha256")) for p in prior):
        raise ValueError("Reused scan")
    if digest(Path(__file__).with_name("mark_recheck.py"))!=(
            "63d60d49476bee8e5ec5554c68d687b27d724ece64f5584e651c800ecf6f6afb"):
        raise ValueError("Changed follow-up detector")
    if args.run:
        render(SPECTRA,True)
    infer = recognizer()

    before = evaluate(SPECTRA,whole_views(infer))
    after = audit(SPECTRA,before,infer)
    path = OUT/"spectra.json"
    result = dict(review_only=True,before=before,after=after)
    if args.run and not path.exists():
        path.write_text(json.dumps(result,allow_nan=False,indent=2)+"\n")
    if json.loads(path.read_bytes())!=result:
        raise ValueError("Changed spectra replay")
    print("Frozen",before["development"],"rechecked",after["counts"])
    if after["counts"]!=Counter(tail_tail=68,integer_unknown=9):
        raise SystemExit("Incomplete or unsafe punctuation")


if __name__=="__main__":
    main()
