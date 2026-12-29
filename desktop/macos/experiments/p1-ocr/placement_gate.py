"""Audit recovered neighbors against complete, visually reviewed source cells."""

import hashlib
import json
import sys
from collections import Counter
from pathlib import Path

from PIL import Image

from artifacts import ROOT, load_page
from neighbor_bands import pixels
from neighbor_gate import evaluate
from stage_rasters import independent


def address(regions, mark):
    a, b, c, d = mark
    found = []
    for region in regions:
        for i, (y, bottom) in enumerate(zip(region["y"], region["y"][1:])):
            for j, (x, right) in enumerate(zip(region["x"], region["x"][1:])):
                if x <= a and y <= b and c <= right and d <= bottom:
                    found.append((region, i, j, [x,y,right,bottom]))
    if len(found) != 1:
        raise ValueError(f"Missing or ambiguous complete cell: {mark}")
    return found[0]


def complete(ink, cell, mark):
    # Remove only a small boundary margin for table rules. A second line,
    # unit or symbol outside the measured word prevents full-cell credit.
    x,y,r,b = cell
    l,t,right,bottom = mark
    if not (0 <= x <= l < right <= r <= ink.shape[1] and 0 <= y <= t < bottom <= b <= ink.shape[0]):
        return False
    interior = ink[y+3:b-3,x+3:r-3].copy()
    interior[max(0,t-y-4):bottom-y-2, max(0,l-x-4):right-x-2] = 0
    return bool(interior.size and ink[t:bottom,l:right].any() and interior.sum() <= 2)


def check_page(pdf, regions, endpoints):
    path = ROOT/"input"/(pdf+".json")
    _, key = load_page(path)
    image = Image.open(path.with_suffix(".png")).convert("L")
    other = independent(path, key).resize(image.size, Image.Resampling.LANCZOS)
    scenes = pixels(image)[0], pixels(other)[0]
    records = json.loads((ROOT/"neighbors-all"/path.name).read_bytes())
    accepted = {}
    for table in records:
        for entry in table["candidates"]:
            token = entry["token"]
            if not entry["supported"] or token["start"] not in endpoints:
                continue
            region, i, j, box = address(regions, entry["mark"])
            literal = region["values"][i][j]
            reasons = [region["hold"]] if "hold" in region else []
            if literal != token["text"]:
                reasons.append("not whole literal")
            if not all(complete(ink, box, entry[k]) for ink,k in zip(scenes,("mark","other"))):
                reasons.append("unaccounted ink or crossing")
            decision = dict(row=region["rows"][i], column=region["columns"][j],
                            box=box, literal=literal, reasons=reasons)
            if accepted.setdefault(token["start"], decision) != decision:
                raise ValueError("Conflicting interpretations of a token")
    if set(accepted) != endpoints or len({tuple(v["box"]) for v in accepted.values()}) != len(accepted):
        raise ValueError("Missing or duplicated cell placement")
    return accepted


def adjacent(a, direction, b):
    if direction == "right":
        return (a["row"] == b["row"] and a["column"] != b["column"]
                and a["box"][2] == b["box"][0] and a["box"][1::2] == b["box"][1::2])
    return (direction == "down" and a["column"] == b["column"] and a["row"] != b["row"]
            and a["box"][3] == b["box"][1] and a["box"][::2] == b["box"][::2])


def audit():
    checkpoint = evaluate()
    witnesses = checkpoint["witnesses"]
    review = json.loads(Path(__file__).with_name("placement-review.json").read_bytes())
    if checkpoint["blockers"] or hashlib.sha256(json.dumps(witnesses, sort_keys=True).encode()).hexdigest() != review["witness_sha256"]:
        raise ValueError("Changed optical links require fresh review")
    endpoints = {}
    for group in witnesses.values():
        for link in group:
            endpoints.setdefault(link["pdf"], set()).update(link[k]["start"] for k in ("first","second"))
    decisions = {}
    for pdf, ids in endpoints.items():
        regions = [r for r in review["regions"] if pdf.startswith("tables/"+r["page"])]
        decisions[pdf] = check_page(pdf, regions, ids)
    results = {}
    physical = set()
    for rid, group in witnesses.items():
        reasons = {"multiple printed locations"} if len(group) != 1 else set()
        for link in group:
            ids = [link[k]["start"] for k in ("first","second")]
            a,b = (decisions[link["pdf"]][n] for n in ids)
            if not adjacent(a,link["direction"],b):
                reasons.add("nonadjacent full cells")
            elif not a["reasons"] and not b["reasons"]:
                physical.add((link["pdf"], *ids))
            reasons.update(a["reasons"]+b["reasons"])
        results[rid] = sorted(reasons)
    cells = [c for page in decisions.values() for c in page.values()]
    totals = dict(cells=len(cells), complete=sum(not c["reasons"] for c in cells),
                  pairs=len(physical), references=len(results), unique=sum(not r for r in results.values()))
    report = dict(totals=totals, cells=decisions, holds=results, review_only=True)
    return report, witnesses


def main():
    report, _ = audit()
    (ROOT/"placement-checkpoint.json").write_text(json.dumps(report,indent=2)+"\n")
    print(report["totals"], Counter(reason for errors in report["holds"].values() for reason in errors))
    if "--check" in sys.argv and any(report["holds"].values()):
        raise SystemExit("Unverified or ambiguous cell pairs")


if __name__ == "__main__":
    main()
