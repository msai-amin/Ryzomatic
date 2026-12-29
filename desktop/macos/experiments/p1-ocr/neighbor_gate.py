"""Score local optical adjacency without changing any grid or cell decision."""

import hashlib
import json
import sys
from collections import Counter

from PIL import Image

from artifacts import ROOT, evidence, load_page
from checkpoint import cohorts
from context_cells import process
from neighbor_bands import check_text, line_text, links, measure, pixels
from score import DATA, DIRECTIONS, compare, table_hits
from stage_rasters import independent


def validated_edges(pdf):
    path = ROOT/"input"/(pdf+".json")
    page, key = load_page(path)
    pred = json.loads((ROOT/"predictions"/(pdf+".json")).read_bytes())
    digest = hashlib.sha256((DATA/pdf).read_bytes()).hexdigest()
    if key != pred["fingerprint"] or digest != page["digest"] or digest != pred["digest"]:
        raise ValueError("Changed prediction or source")
    grids = [grid for grid in pred["grids"] if grid]
    if not grids:
        return
    records = json.loads((ROOT/"neighbors-all"/path.name).read_bytes())
    first = Image.open(path.with_suffix(".png")).convert("L")
    second = independent(path, key)
    if second.size != tuple(2*x for x in first.size):
        raise ValueError("Wrong raster dimensions")
    scenes = pixels(first), pixels(second.resize(first.size, Image.Resampling.LANCZOS))
    seen = set()
    for grid, record in zip(grids, records, strict=True):
        if record["fingerprint"] != key or record["digest"] != page["digest"]:
            raise ValueError("Stale neighbor record")
        evidence(page, [grid], True)
        candidates = record["candidates"]
        tokens = []
        for token in (t for row in grid for t in row if t):
            a, b = [measure(scene, token["box"]) for scene in scenes]
            if a and b and max(abs(x-y) for x,y in zip(a,b)) <= 3:
                tokens.append((token, a, b))
        for c, expected in zip(candidates, tokens, strict=True):
            supported = check_text(c["token"]["text"], line_text(c["vision"]), c.get("independent", []))
            if (c["token"], c["mark"], c["other"]) != expected or c["supported"] != supported:
                raise ValueError("Changed neighbor evidence")
        if links(candidates, *scenes) != record["edges"]:
            raise ValueError("Non-reciprocal or obstructed optical link")
        for a, direction, b in record["edges"]:
            first_token, second_token = candidates[a]["token"], candidates[b]["token"]
            location = first_token["start"], direction, second_token["start"]
            if location not in seen:
                seen.add(location)
                yield first_token, direction, second_token


def matches(ref, first, direction, second):
    required = {k: ref[k] for k in DIRECTIONS if ref.get(k) is not None}
    if len(required) != 1:
        raise ValueError("Expected one neighboring value")
    reverse = {"right": "left", "down": "up"}[direction]
    return ((ref["cell"] == first and required.get(direction) == second)
            or (ref["cell"] == second and required.get(reverse) == first))


def evaluate():
    frozen = json.loads((ROOT/"checkpoint.json").read_bytes())["splits"]
    labels = json.loads((ROOT/"modern-checkpoint.json").read_bytes())["tables"]["cells"]
    status = {(c["pdf"], c["token"]["start"]): c["status"] for c in labels}
    totals, splits, witnesses, blockers = Counter(), {}, {}, []
    physical = set()
    for name, pages in cohorts().items():
        if not name.startswith("tables"):
            continue
        native, prior, review, recovered = set(), set(), set(), set()
        for pdf, refs in pages:
            grids = json.loads((ROOT/"input"/(pdf+".native")).read_bytes())["grids"]
            tables = process(pdf, replay=True)
            native.update(table_hits(refs, grids)[1])
            prior.update(table_hits(refs, grids + [t["masked"] for t in tables])[1])
            review.update(table_hits(refs, grids + [t["original"]["proposal"] for t in tables])[1])
            for a, d, b in validated_edges(pdf):
                for ref in refs:
                    rid = ref["id"]
                    if rid in prior or not matches(ref, a["text"], d, b["text"]):
                        continue
                    recovered.add(rid)
                    physical.add((pdf, a["start"], d, b["start"]))
                    old = [status.get((pdf, t["start"]), "unreviewed") for t in (a, b)]
                    witnesses.setdefault(rid, []).append(dict(pdf=pdf, first=a, direction=d, second=b, prior=old))
        base = frozen[name]["adjacent"]
        if compare(review, prior) != base["review"] or compare(native, prior) != base["native"]:
            raise ValueError("Earlier adjacency results changed")
        candidate = prior | recovered
        result = dict(native=compare(native, candidate), review=compare(review, candidate),
                      previous=compare(prior, candidate))
        splits[name] = result
        totals.update(references=sum(len(refs) for _, refs in pages), prior=len(prior), review=len(review),
                      candidate=len(candidate), restored=len((review-prior) & recovered))
        if result["review"]["lost"] or not result["native"]["gained"]:
            blockers.append(name)
    totals["physical"] = len(physical)
    totals["ambiguous"] = sum(len(group) > 1 for group in witnesses.values())
    if totals["references"] != 293 or totals["candidate"] < 161:
        blockers.append("reference set or optical coverage regressed")
    return dict(totals=totals, splits=splits, witnesses=witnesses, blockers=blockers, review_only=True)


if __name__ == "__main__":
    report = evaluate()
    (ROOT/"neighbor-checkpoint.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
    print(report["totals"], report["blockers"])
    if "--check" in sys.argv and report["blockers"]:
        raise SystemExit(1)
