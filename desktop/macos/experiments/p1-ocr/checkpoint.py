"""Offline promotion gate. Read frozen outputs, never select by reference."""

import argparse
import hashlib
import json
from collections import Counter
from pathlib import Path

from audit import fingerprint, judgments, render
from context_cells import process
from math_review import review
from score import DATA, ROOT, compare, math_hits, score, select, splits, table_hits


def cohorts():
    groups = splits(True, True, True)
    seen = {r["url"] for pages in groups.values() for _, refs in pages for r in refs}
    prior = {pdf for pdf, _ in select("table_tests")}
    for name, options in (("math-next", select("arxiv_math")[36:48]),
                          ("tables-text", select("table_tests", numeric=False))):
        fresh = []
        for pdf, refs in options:
            urls = {r["url"] for r in refs}
            if pdf in prior or len(urls) != 1 or urls & seen:
                continue
            fresh.append((pdf, refs))
            seen.update(urls)
            if len(fresh) == 12:
                break
        groups[name] = fresh
    for name, pages in groups.items():
        expected = {"math-historical": 36, "tables-remaining": 15}.get(name, 12)
        if len(pages) != expected:
            raise ValueError(f"Changed split: {name}")
    return groups


def math_trial(name, pages, render_hits=False):
    # Score also replays the frozen segmentation, prior cleanup and scientific
    # reconstruction. A changed draft cannot silently lower the comparator.
    prior = score(name, pages, "segmented", True, True)
    before, after = set(), set()
    attempts = Counter()
    evidence = []
    for pdf, refs in pages:
        base, run, drafts = review(pdf)
        prior_hits = math_hits(refs, base["latex"])
        hits = math_hits(refs, drafts)
        before.update(prior_hits)
        after.update(hits)
        slots = iter(range(len(base["latex"]), len(drafts)))
        new = {r["index"] if "index" in r else next(slots): r for r in run["drafts"]}
        for ref in refs:
            if ref["id"] not in hits - prior_hits:
                continue
            i = next(i for i in new if math_hits([ref], [drafts[i]]))
            record = new.pop(i)
            evidence.append(dict(pdf=pdf, id=ref["id"], box=record["box"], latex=drafts[i],
                                 retry="index" in record))
            if render_hits:
                render(pdf, record["box"], ROOT / "source-math" / f"{name}-{len(evidence)}")
        attempts.update("retry" if "index" in item else "inline" for item in run["drafts"])
        attempts["drafts_added"] += sum(map(bool, drafts))-sum(map(bool, base["latex"]))
    floor = {"math-historical": (458, 59), "math-extra": (26, 4), "math-holdout": (19, 0),
             "math-validation": (12, 4), "math-next": (12, 3)}
    n, hits = floor[name]
    if (prior["references"] != n or len(before) < hits or prior["exact"]["candidate"] != len(before)
            or any(prior[k]["lost"] for k in ("exact", "vs_prior", "vs_display", "vs_segmented"))):
        raise ValueError(f"Changed prior results: {name}")
    return dict(references=n, attempts=attempts, exact=compare(before, after), evidence=evidence)


def check_grid(table, source, totals):
    original = table["original"]
    grid = original["proposal"]
    hits = []
    for cell in judgments(grid, source["rows"]):
        i, j = cell["row"]-1, cell["column"]-1
        status = cell["status"]
        if original["checks"][i][j]["reason"] == "corroborated" and status != "verified":
            raise ValueError("Flagged cell passed OCR")
        accepted = table["masked"][i][j]
        if accepted and (accepted != cell["token"] or status != "verified"):
            raise ValueError("Unverified cell in preview")
        totals[status] += 1
        totals["previous"] += bool(original["masked"][i][j])
        totals["kept"] += bool(accepted)
        totals["numbers"] += bool(accepted and i and j)
        if accepted and not original["masked"][i][j]:
            hits.append([i+1, j+1])
    labels = {f"{i+1},{j+1}": t["text"] for i, row in enumerate(table["masked"])
              for j, t in enumerate(row) if t and "parts" in t}
    if labels != source.get("axes", {}):
        raise ValueError("Missing or unreviewed context labels")
    totals["labels"] += len(labels)
    return dict(pdf=source["pdf"], fingerprint=source["fingerprint"], recovered=hits, labels=labels)


def table_trial(name, pages, reviews, audit):
    prior = score(name, pages, fallback=True, extended=True)
    totals = Counter()
    targets, neighbors = [set() for _ in range(4)], [set() for _ in range(4)]
    for pdf, refs in pages:
        native = json.loads((ROOT / "input" / (pdf+".native")).read_bytes())["grids"]
        tables = process(pdf, replay=True)
        digest = hashlib.sha256((DATA/pdf).read_bytes()).hexdigest()
        for table in tables:
            ident = fingerprint(digest, table["original"]["proposal"])
            record = reviews.pop(ident, None)
            if not record or record["pdf"] != pdf:
                raise ValueError(f"Unreviewed fallback: {pdf}")
            audit.append(check_grid(table, record, totals))
        sets = [[], [t["original"]["proposal"] for t in tables],
                [t["original"]["masked"] for t in tables], [t["masked"] for t in tables]]
        for i, extra in enumerate(sets):
            cells, pairs = table_hits(refs, native + extra)
            targets[i].update(cells)
            neighbors[i].update(pairs)
    result = dict(references=prior["references"], audit=totals)
    for label, metric in (("targets", targets), ("adjacent", neighbors)):
        native, unfiltered, old, new = metric
        if len(native) != prior[label]["native"] or len(unfiltered) != prior[label]["candidate"]:
            raise ValueError(f"Changed table trial: {name}")
        result[label] = dict(native=compare(native, new), review=compare(unfiltered, new),
                             previous=compare(old, new))
    return result


def validate_baselines(reports):
    previous = [r for k, r in reports.items() if k.startswith("tables-") and k != "tables-text"]
    if sum(r["references"] for r in previous) != 215 or reports["tables-text"]["references"] != 78:
        raise ValueError("Changed table sample")
    for metric, floors in (("targets", (128, 146, 131)), ("adjacent", (108, 119, 111))):
        for key, floor in zip(("native", "review", "previous"), floors, strict=True):
            if sum(r[metric][key]["native"] for r in previous) < floor:
                raise ValueError(f"Changed table baseline: {metric} {key}")
    if sum(r["audit"]["previous"] for r in previous) < 18:
        raise ValueError("Lost previous preview evidence")


def blockers(reports):
    failures = []
    for name, report in reports.items():
        if name.startswith("math-"):
            if report["exact"]["lost"]:
                failures.append(f"{name}: exact IDs lost")
            if not report["exact"]["candidate"] or (name == "math-next" and not report["exact"]["gained"]):
                failures.append(f"{name}: no demonstrated gain")
            continue
        for metric in ("targets", "adjacent"):
            for base, change in report[metric].items():
                if change["lost"]:
                    failures.append(f"{name}: {len(change['lost'])} {metric} lost vs {base}")
        if not report["adjacent"]["native"]["gained"]:
            failures.append(f"{name}: no new neighbor match")
        if report["audit"].get("verified", 0) > report["audit"].get("kept", 0):
            failures.append(f"{name}: verified cells withheld")
    return failures


def evaluate(groups, render_hits=False):
    paths = [pdf for pages in groups.values() for pdf, _ in pages]
    if len({hashlib.sha256((DATA/p).read_bytes()).digest() for p in paths}) != len(paths):
        raise ValueError("Repeated PDF bytes")
    records = [r for file in ("review.json", "context-review.json")
               for r in json.loads(Path(__file__).with_name(file).read_bytes())]
    reviews = {r["fingerprint"]: r for r in records}
    if len(reviews) != len(records):
        raise ValueError("Duplicate review")
    results, audit = {}, []
    for name, pages in groups.items():
        if name.startswith("math-"):
            result = math_trial(name, pages, render_hits)
            print(name, result["exact"]["native"], result["exact"]["candidate"], "/", result["references"])
        else:
            result = table_trial(name, pages, reviews, audit)
            print(name, dict(result["audit"]))
        results[name] = result
    if reviews:
        raise ValueError("Not all proposals evaluated")
    validate_baselines(results)
    return dict(splits=results, grids=audit, blockers=blockers(results))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--render", action="store_true", help="Render new full-expression hits with Poppler")
    args = parser.parse_args()
    groups = cohorts()
    if args.list:
        print("\n".join(pdf for pages in groups.values() for pdf, _ in pages))
        return
    report = evaluate(groups, args.render)
    (ROOT/"checkpoint.json").write_text(json.dumps(report, indent=2) + "\n")
    if args.check and report["blockers"]:
        raise SystemExit("\n".join(report["blockers"]))


if __name__ == "__main__":
    main()
