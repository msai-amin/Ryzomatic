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
from modern import serialize
from multiline import reconcile
from row_context import analyze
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


def open_trial(groups, results):
    # Join to the frozen audit only after replay. An exact reread alone is
    # not a verified location, and a location is not a pair of axis labels.
    source = {(c["fingerprint"], c["row"], c["column"]): c for c in results["cells"]}
    pending = {r["fingerprint"]: r["paths"] for r in records("row-review.json")}
    counts, evidence = Counter(), []
    for name, pages in groups.items():
        if not name.startswith("tables-"):
            continue
        for pdf, _ in pages:
            page, _ = load_page(ROOT/"input"/(pdf+".json"))
            for row in analyze(pdf):
                identity = fingerprint(page["digest"], row["proposal"])
                if row["paths"] != pending.pop(identity, []):
                    raise ValueError(f"Row paths require visual review: {pdf}")
                counts["paths"] += len(row["paths"])
                for cell in row["positions"]:
                    original = source.pop((identity, cell["row"], cell["column"]))
                    if original["pdf"] != pdf or original["token"] != cell["token"]:
                        raise ValueError("Changed original cell")
                    cell.update(group=original["group"], previous=original["result"])
                    if cell["supported"]:
                        counts[original["group"]] += 1
                        if original["group"] == "withheld":
                            counts[original["result"]] += 1
                    else:
                        counts["abstained"] += 1
                if row["labels"] or row["positions"]:
                    evidence.append(dict(pdf=pdf, fingerprint=identity, labels=row["labels"],
                                         paths=row["paths"], positions=row["positions"],
                                         borderless=row.get("borderless")))
    if pending:
        raise ValueError("Lost a reviewed row hierarchy")
    return dict(counts=counts, evidence=evidence)


def preserve_structure(previous, results, displays):
    if not previous["review_only"] or results != previous["tables"]:
        raise ValueError("Changed independent cell or merged header evidence")
    for old, new in zip(previous["displays"], displays, strict=True):
        if old == new:
            continue
        if (old["latex"] or not new["latex"] or new["method"] != "paired-fences"
                or old != dict(new, latex="", method="continuation")):
            raise ValueError("Changed earlier display or source location")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--open-layout", action="store_true",
                        help="Compare paired fences and open table evidence to the structure checkpoint")
    parser.add_argument("--modern", action="store_true", help="Replay the open trial, then score modern notation and natural tables")
    args = parser.parse_args()
    if args.modern:
        args.open_layout = True
    groups = cohorts()
    baseline = evaluate(groups)
    previous = json.loads((ROOT/"structure-checkpoint.json").read_bytes()) if args.open_layout else None
    failures = list(baseline["blockers"])
    math, displays, changes = {}, [], []
    for name, floor in (("math-historical", 63), ("math-extra", 7), ("math-holdout", 1),
                        ("math-validation", 4), ("math-next", 5)):
        prior, trial, opened = set(), set(), set()
        for pdf, refs in groups[name]:
            before, after, attempts = recover(pdf, reconcile if args.open_layout else None)
            if args.open_layout:
                # Replay the preceding structure trial without the new fallback.
                before = after.copy()
                for entry in attempts:
                    if entry["method"] == "paired-fences":
                        before[entry["index"]] = ""
            displays.extend(attempts)
            prior.update(math_hits(refs, before))
            opened.update(math_hits(refs, after))
            if args.modern:
                for index, draft in enumerate(after):
                    text = serialize(draft)
                    if text != draft:
                        changes.append(dict(pdf=pdf, index=index, prior=draft, latex=text))
                        after[index] = text
            trial.update(math_hits(refs, after))
        expected = baseline["splits"][name]["exact"]["candidate"]
        if args.open_layout:
            saved = previous["math"][name]
            if (expected != saved["native"] or saved["lost"] or set(saved["gained"]) - prior
                    or (name == "math-historical" and len(prior) < 64)):
                raise ValueError(f"Changed structure results: {name}")
            expected = saved["candidate"]
        if len(prior) != expected or len(prior) < floor:
            raise ValueError(f"Changed baseline: {name}")
        if args.modern:
            if prior - opened:
                raise ValueError("Lost a prior expression during open replay")
            prior = opened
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
    dest = ROOT/"structure-checkpoint.json"
    if args.open_layout:
        dest = ROOT/"open-checkpoint.json"
        preserve_structure(previous, results, displays)
        report["row_context"] = open_trial(groups, results)
        counts = report["row_context"]["counts"]
        print("Open layout", counts)
        if counts["flagged"]:
            failures.append("Open placement conflicts with a flagged proposal")
        if (results["counts"]["withheld"]["closed"] != 33
                or sum(len(h["paths"]) for h in results["headers"]) != 4):
            failures.append("Lost closed-cell or merged header evidence")
    if args.modern:
        from natural import validate

        previous = json.loads((ROOT/"open-checkpoint.json").read_bytes())
        if (not previous["review_only"] or report["row_context"] != previous["row_context"]
                or displays != previous["displays"] or results != previous["tables"]
                or any(v["native"] != previous["math"][k]["candidate"] for k, v in math.items())):
            raise ValueError("Changed open checkpoint evidence")
        dest = ROOT/"modern-checkpoint.json"
        report["changes"] = changes
        natural = report["natural"] = validate(groups)
        for name in ("automatic", "supplied", "refined"):
            if natural[name]["errors"] or natural[name]["correct"] < natural[name]["total"]:
                failures.append(f"natural-{name}: incorrect or unsupported cells")
    dest.write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
    if args.check and failures:
        raise SystemExit("\n".join(failures))


if __name__ == "__main__":
    main()
