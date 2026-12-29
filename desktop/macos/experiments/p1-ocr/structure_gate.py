"""Compare structure trials with all frozen baselines. Never write to an app index."""

import argparse
import json
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from audit import fingerprint, judgments
from checkpoint import cohorts, evaluate
from context_cells import process
from independent_cells import agrees, closed_rect, render
from ruled_headers import lattice, local_span, words_in
from score import compare, math_hits
from structure_review import recover
from verify_cells import inside


def records(name):
    return json.loads(Path(__file__).with_name(name).read_bytes())


def audit_cells(page, table, frozen, labels, layout=None):
    grid = table["original"]["proposal"]
    if frozen["proposal"] != grid:
        raise ValueError("Changed cell proposal")
    for entry, reread in zip(judgments(grid, labels), frozen["cells"], strict=True):
        i, j = entry["row"]-1, entry["column"]-1
        if (i, j) != (reread["row"], reread["col"]):
            raise ValueError("Missing or duplicated reread")
        kept = table["masked"][i][j] is not None
        group = "kept" if kept else "withheld" if entry["status"] == "verified" else "flagged"
        token = entry["token"]
        literal = agrees([token], reread["literal"])
        rect = reread["rect"]
        full = reread["full"] is not None and agrees([token], reread["full"])
        if rect != closed_rect(layout, grid, i, j):
            raise ValueError("Changed physical cell boundaries")
        supported = bool(rect and inside(token, rect) and words_in(page, rect) == [token])
        if (reread["full"] is not None) != supported:
            raise ValueError("Untraceable closed cell")
        stage = "closed" if full else "literal_only" if literal else "unresolved"
        yield dict(entry, group=group, result=stage, literal_agrees=literal,
                   crop=reread["literal"], bounds=rect, full=reread["full"])


def audit_spans(pdf, page, ink, headers, frozen, expected):
    source = [span for spans in headers["proposals"] for span in spans]
    for span, result in zip(source, frozen["spans"], strict=True):
        if any(result[k] != value for k, value in span.items()):
            raise ValueError("Changed span")
        same = all(agrees(tokens, words) for tokens, words in
                   zip(span["tokens"], result["readings"], strict=True))
        if result["text_agrees"] != same or (result["paths"] and not same):
            raise ValueError("Mismatched header reading")
        boxes = local_span(ink, span["parent"], span["children"], span["tokens"][0] if same else ())
        if result["boxes"] != boxes:
            raise ValueError("Changed physical header boundaries")
        if same:
            visual = expected.pop((pdf, tuple(span["parent"])), None)
            if visual is None or visual["paths"] != result["paths"]:
                raise ValueError("Header needs new visual review")
        if result["paths"]:
            for tokens, box, words in zip(span["tokens"], result["boxes"], result["measured"], strict=True):
                if not agrees(tokens, words) or words_in(page, box) != tokens:
                    raise ValueError("Unverified title")
            names = [" ".join(t["text"] for t in row) for row in span["tokens"]]
            if result["paths"] != [[names[0], leaf] for leaf in names[1:]]:
                raise ValueError("Incorrect header assignment")
        yield dict(pdf=pdf, parent=span["parent"], text_agrees=same, paths=result["paths"])


def tables(groups):
    pending = {(s["pdf"], tuple(s["box"])): s for s in records("header-review.json")}
    labels = {s["fingerprint"]: s for s in records("review.json")+records("context-review.json")}
    counts = {group: Counter() for group in ("kept", "withheld", "flagged")}
    audit, spans = [], []
    for name, pages in groups.items():
        if not name.startswith("tables-"):
            continue
        for pdf, _ in pages:
            path = ROOT/"input"/(pdf+".json")
            page, key = load_page(path)
            frozen, headers = [json.loads((ROOT/d/path.name).read_bytes())
                               for d in ("independent-cells", "header-review")]
            if any(r["fingerprint"] != key or r["digest"] != page["digest"] or not r["review_only"]
                   for r in (frozen, headers)):
                raise ValueError(f"Changed audit source: {pdf}")
            prior = process(pdf, replay=True)
            if prior or frozen["spans"]:
                with Image.open(path.with_suffix(".png")) as source_image:
                    size = source_image.size
                image = render(pdf, size).resize(size, Image.Resampling.LANCZOS)
                ink = np.asarray(image) < 165
            else:
                ink = None
            spans.extend(audit_spans(pdf, page, ink, headers, frozen, pending))
            pred = json.loads((ROOT/"predictions"/(pdf+".json")).read_bytes())
            if pred["detections"] != headers["detections"]:
                raise ValueError("Changed header source")
            for table, reread in zip(prior, frozen["tables"], strict=True):
                identity = fingerprint(page["digest"], table["original"]["proposal"])
                source = labels.pop(identity)
                position = pred["grids"].index(table["original"]["proposal"])
                layout = lattice(image, pred["detections"][position])
                for cell in audit_cells(page, table, reread, source["rows"], layout):
                    counts[cell["group"]][cell["result"]] += 1
                    audit.append(dict(pdf=pdf, fingerprint=identity, **cell))
    if pending or labels or [counts[k].total() for k in ("kept", "withheld", "flagged")] != [28, 130, 94]:
        raise ValueError("Incomplete independent review")
    return dict(counts=counts, headers=spans, cells=audit)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    groups = cohorts()
    baseline = evaluate(groups)
    failures = list(baseline["blockers"])
    math, displays = {}, []
    for name, floor in (("math-historical", 63), ("math-extra", 7), ("math-holdout", 1),
                        ("math-validation", 4), ("math-next", 5)):
        prior, trial = set(), set()
        for pdf, refs in groups[name]:
            before, after, attempts = recover(pdf)
            displays.extend(attempts)
            prior.update(math_hits(refs, before))
            trial.update(math_hits(refs, after))
        if len(prior) != baseline["splits"][name]["exact"]["candidate"] or len(prior) < floor:
            raise ValueError(f"Changed baseline: {name}")
        math[name] = compare(prior, trial)
        print(name, len(prior), len(trial))
        if prior-trial:
            failures.append(f"{name}: previous exact IDs lost")
    if not any(row["gained"] for name, row in math.items() if name != "math-historical"):
        failures.append("No additional exact modern expression")
    results = tables(groups)
    print(results["counts"])
    if results["counts"]["flagged"]["closed"] or results["counts"]["kept"]["closed"] != 28:
        failures.append("Independent check conflicts with a prior cell judgment")
    report = dict(math=math, displays=displays, tables=results, blockers=failures, review_only=True)
    (ROOT/"structure-checkpoint.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
    if args.check and failures:
        raise SystemExit("\n".join(failures))


if __name__ == "__main__":
    main()
