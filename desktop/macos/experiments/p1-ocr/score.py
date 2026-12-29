"""Score frozen outputs, never import a model or execute generated LaTeX."""

import argparse
import hashlib
import json
import re
from collections import Counter, defaultdict

from artifacts import ROOT, evidence, load_page
from fallback import additions
from reconstruct import review_drafts

DATA = ROOT.parent / "independent"
LABELS = {
    "arxiv_math": "5c1ba4770168a2312bf248c8b0125ed2279ec9f664ce64ba7cb52e3c41e4987c",
    "old_scans_math": "aa514fb0c4c06aa077cadf316c2aede9716f62088ea1011683e059f7be67a8bd",
    "table_tests": "e37a99bd60de56c62cd3f4c1b7910b603641901c15ae119f849ffefa86cde120",
}
DIRECTIONS = {"up": (-1, 0), "down": (1, 0), "left": (0, -1), "right": (0, 1)}


def select(name, *, numeric=True):
    data = (DATA / f"{name}.jsonl").read_bytes()
    if hashlib.sha256(data).hexdigest() != LABELS[name]:
        raise ValueError(f"Unexpected reference revision: {name}")
    pages = defaultdict(list)
    for line in data.splitlines():
        ref = json.loads(line)
        if ref.get("checked") != "verified":
            continue
        if name == "table_tests":
            if not ref.get("cell") or (numeric and not re.fullmatch(r"[+-]?[0-9]+(?:\.[0-9]+)?", ref["cell"])):
                continue
            if not any(ref.get(k) is not None for k in DIRECTIONS):
                continue
        elif ref["type"] != "math" or not ref.get("math"):
            continue
        pages[ref["pdf"]].append(ref)
    return [(key, pages[key]) for key in sorted(pages, key=lambda k: (-len(pages[k]), k))]


def splits(fallback=False, holdout=False, extended=False):
    tables = select("table_tests")
    groups = {
        "tables-dev": tables[:12],
        "tables-reserve": tables[12:24],
        "tables-extra": tables[24:36],
        "math-historical": select("old_scans_math"),
        "math-extra": select("arxiv_math")[:12],
    }
    if fallback:
        groups["tables-fresh"] = tables[36:48]
    if holdout:
        known = {ref["url"] for pages in groups.values() for _, refs in pages for ref in refs}
        prior_paths = {p for pages in groups.values() for p, _ in pages}
        math = select("arxiv_math")
        added = {"tables-holdout": tables[48:60], "math-holdout": math[12:24]}
        if extended:
            added.update({"math-validation": math[24:36], "tables-validation": tables[60:72],
                          "tables-remaining": tables[72:]})
        groups.update(added)
        for path, refs in (item for pages in added.values() for item in pages):
            urls = {ref["url"] for ref in refs}
            if path in prior_paths or len(urls) != 1 or urls & known:
                raise ValueError(f"Overlapping or ambiguous source: {path}")
            known.update(urls)
            prior_paths.add(path)
    return groups


def math_hits(refs, drafts):
    remaining = Counter("".join(text.split()) for text in drafts)
    hits = set()
    for ref in refs:
        value = "".join(ref["math"].split())
        if remaining[value]:
            remaining[value] -= 1
            hits.add(ref["id"])
    return hits


def table_hits(refs, grids):
    targets, pairs = set(), set()
    for grid in grids:
        def at(r, c):
            if 0 <= r < len(grid) and 0 <= c < len(grid[r]) and grid[r][c]:
                return grid[r][c]["text"]
            return None

        for i, row in enumerate(grid):
            for j, cell in enumerate(row):
                if not cell:
                    continue
                for ref in refs:
                    if ref["cell"] != cell["text"]:
                        continue
                    targets.add(ref["id"])
                    if all(ref.get(k) is None or at(i+y, j+x) == ref[k]
                           for k, (y, x) in DIRECTIONS.items()):
                        pairs.add(ref["id"])
    return targets, pairs


def compare(native, predicted):
    return {"native": len(native), "candidate": len(predicted),
            "lost": sorted(native - predicted), "gained": sorted(predicted - native)}


def blockers(name, report):
    reasons = []
    primary = "exact" if name.startswith("math") else "adjacent"
    for metric in [primary] + (["targets"] if primary == "adjacent" else []):
        lost = len(report[metric]["lost"])
        if lost:
            reasons.append(f"{name}: lost {lost} {metric} IDs")
    if report[primary]["candidate"] <= report[primary]["native"]:
        reasons.append(f"{name}: no {primary} improvement")
    if report.get("vs_display", {}).get("lost"):
        reasons.append(f"{name}: lost a previously exact display")
    if report.get("vs_segmented", {}).get("lost"):
        reasons.append(f"{name}: reconstruction lost a segmented exact match")
    for metric in ("vs_prior", "filtered_targets", "filtered_pairs"):
        lost = report.get(metric, {}).get("lost", [])
        if lost:
            reasons.append(f"{name}: lost {len(lost)} {metric} IDs")
    if "vs_prior" in report:
        floor = {"math-historical": 49, "math-validation": 2}.get(name, 0)
        if report["vs_prior"]["native"] < floor:
            reasons.append(f"{name}: previous reconstruction below frozen floor")
    if "filtered_pairs" in report:
        floors = {"tables-dev": (29, 20), "tables-reserve": (37, 32), "tables-extra": (31, 24),
                  "tables-fresh": (17, 16), "tables-holdout": (14, 11), "tables-validation": (11, 9),
                  "tables-remaining": (7, 7)}
        targets, pairs = floors[name]
        if report["targets"]["candidate"] < targets or report["adjacent"]["candidate"] < pairs:
            reasons.append(f"{name}: fallback below frozen floor")
    return reasons


def score(name, pages, decoder="predictions", fallback=False, extended=False):
    math = name.startswith("math")
    result = Counter(pages=len(pages))
    hits, targets = [set(), set()], [set(), set()]
    displays, segmented = set(), set()
    prior, filtered_targets, filtered_pairs = set(), set(), set()
    ids = set()
    for pdf, refs in pages:
        path = ROOT / "input" / (pdf + ".json")
        page, fingerprint = load_page(path)
        native = json.loads(path.with_suffix(".native").read_bytes())
        folder = decoder if math else "predictions"
        predicted = json.loads((ROOT / folder / (pdf + ".json")).read_bytes())
        digest = hashlib.sha256((DATA / pdf).read_bytes()).hexdigest()
        if predicted["fingerprint"] != fingerprint or not all(
                obj["digest"] == digest for obj in (page, native, predicted)):
            raise ValueError(f"Wrong source: {pdf}")
        ids.update(ref["id"] for ref in refs)
        result["references"] += len(refs)
        result["seconds"] += predicted["seconds"]
        if math:
            regions = predicted["regions"] if decoder in ("detected", "segmented") else page["regions"]
            if len(predicted["math"]) != len(regions):
                raise ValueError(f"Missing prediction: {pdf}")
            result["regions"] += len(regions)
            result["no_regions"] += not regions
            if decoder == "segmented":
                base = json.loads((ROOT / "detected" / (pdf + ".json")).read_bytes())
                if (base["fingerprint"] != fingerprint or base["digest"] != digest
                        or predicted["math"][:len(base["math"])] != base["math"]
                        or regions[:len(base["regions"])] != base["regions"]):
                    raise ValueError(f"Display pass changed: {pdf}")
                displays.update(math_hits(refs, base["math"]))
                segmented.update(math_hits(refs, predicted["math"]))
                result["inline_added"] += sum(r["kind"] == "inline" for r in regions)
                result["lines_added"] += sum(r["kind"] == "line" for r in regions)
                review = json.loads((ROOT / "drafts" / (pdf + ".json")).read_bytes())
                if review != dict(predicted, latex=review_drafts(predicted), review_only=True):
                    raise ValueError(f"Stale or modified drafts: {pdf}")
                drafts = review["latex"]
                if extended:
                    from scientific import assemble

                    prior.update(math_hits(refs, review["latex"]))
                    extra = json.loads((ROOT / "extended" / (pdf + ".json")).read_bytes())
                    output = json.loads((ROOT / "scientific" / (pdf + ".json")).read_bytes())
                    if output != assemble(predicted, extra):
                        raise ValueError(f"Stale scientific drafts: {pdf}")
                    drafts = output["latex"]
                    result["seconds"] += extra["seconds"]
                    result["wide"] += len(extra["wide"])
                    result["inline_skipped"] -= len(extra["wide"])
                    result["regions"] += len(extra["wide"])
                    regions = regions + extra["wide"]
                    for item in extra["recovered"]:
                        result["retries"] += 1
                        if drafts[item["index"]]:
                            result["recovered"] += 1
                            if item["method"] == "lines":
                                result["systems"] += 1
                                result["system_rows"] += len(item["lines"])
                predicted["math"] = drafts
            result["region_ceiling"] += min(len(refs), len(regions))
            if decoder != "predictions":
                result["inline_skipped"] += predicted["inline"]
                result["limit"] += sum(r["stop"] == "limit" for r in predicted["regions"])
        for i, output in enumerate((native, predicted)):
            key = "candidate" if i else "native"
            if math:
                hits[i].update(math_hits(refs, output["math"]))
                result[key+"_drafts"] += sum(bool(d) for d in output["math"])
            else:
                grids = output["grids"]
                if fallback and i == 1:
                    extra = additions(native["grids"], grids, predicted["detections"])
                    result["added_spans"] += evidence(page, extra, True)
                    result["added_grids"] += len(extra)
                    grids = native["grids"] + extra
                    if extended:
                        from verify_cells import checked_tables

                        records = checked_tables(pdf, fingerprint, digest, extra)
                        masked = [r["masked"] for r in records]
                        result["filtered_spans"] += evidence(page, masked, True)
                        left, right = table_hits(refs, native["grids"] + masked)
                        filtered_targets.update(left)
                        filtered_pairs.update(right)
                result[key+"_spans"] += evidence(page, grids, i == 1 and not fallback)
                result[key+"_grids"] += len(grids)
                cells, pairs = table_hits(refs, grids)
                targets[i].update(cells)
                hits[i].update(pairs)
    if len(ids) != result["references"]:
        raise ValueError(f"Duplicate test IDs: {name}")
    report = dict(result)
    report["exact" if math else "adjacent"] = compare(*hits)
    if math and decoder == "segmented":
        report["vs_display"] = compare(displays, hits[1])
        report["vs_segmented"] = compare(segmented, hits[1])
        if extended:
            report["vs_prior"] = compare(prior, hits[1])
    if not math:
        report["targets"] = compare(*targets)
        if extended:
            report["filtered_targets"] = compare(targets[1], filtered_targets)
            report["filtered_pairs"] = compare(hits[1], filtered_pairs)
    return report


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true", help="List selected PDF paths before staging")
    parser.add_argument("--check", action="store_true", help="Exit nonzero on candidate regressions or no gain")
    parser.add_argument("--fallback", action="store_true", help="Test supplementary tables including 12 fresh pages")
    parser.add_argument("--tables-only", action="store_true", help="Report only the independent table gate")
    parser.add_argument("--decoder", choices=["predictions", "native", "detected", "segmented"], default="predictions")
    parser.add_argument("--holdout", action="store_true", help="Include 24 additional document-disjoint sources")
    parser.add_argument("--extended", action="store_true", help="Scientific drafts, cell checks and new splits")
    args = parser.parse_args()
    if args.extended:
        args.fallback = args.holdout = True
        if not args.tables_only:
            args.decoder = "segmented"
    if args.tables_only and args.decoder != "predictions":
        parser.error("Cannot select a math decoder for a tables-only trial")
    if args.holdout and not args.fallback:
        parser.error("--holdout requires --fallback")
    groups = splits(args.fallback, args.holdout, args.extended)
    if args.tables_only:
        groups = {k: v for k, v in groups.items() if k.startswith("tables-")}
    if args.list:
        for pages in groups.values():
            for pdf, _ in pages:
                print(pdf)
        return
    if args.holdout:
        hashes = [hashlib.sha256((DATA / p).read_bytes()).digest()
                  for pages in groups.values() for p, _ in pages]
        if len(set(hashes)) != len(hashes):
            raise ValueError("Repeated PDF in evaluation sets")
    reports = {name: score(name, pages, args.decoder, args.fallback, args.extended) for name, pages in groups.items()}
    failures = [reason for k, v in reports.items() for reason in blockers(k, v)]
    floors = {
        "tables-dev": (12, 60, 23, 16), "tables-reserve": (12, 40, 31, 28),
        "tables-extra": (12, 36, 29, 23), "math-historical": (36, 458, 0, 0),
        "math-extra": (12, 26, 0, 0),
    }
    if args.fallback:
        floors["tables-fresh"] = (12, 25, 15, 15)
    if args.holdout:
        floors["tables-holdout"] = (12, 24, 13, 11)
        floors["math-holdout"] = (12, 19, 0, 0)
    if args.extended:
        floors["math-validation"] = (12, 12, 0, 0)
        floors["tables-validation"] = (12, 15, 11, 9)
        floors["tables-remaining"] = (15, 15, 6, 6)
    if args.tables_only:
        floors = {k: v for k, v in floors.items() if k.startswith("tables-")}
    if floors.keys() != reports.keys():
        raise ValueError("Incomplete evaluation splits")
    for name, (n, refs, targets, pairs) in floors.items():
        row = reports[name]
        if (row["pages"], row["references"]) != (n, refs):
            raise ValueError(f"Unexpected evaluation sample: {name}")
        if targets and (row["targets"]["native"] < targets or row["adjacent"]["native"] < pairs):
            failures.append(f"{name}: native regression")
    output = json.dumps(reports, indent=2)
    suffix = "-fallback" if args.fallback else ""
    if args.holdout:
        suffix += "-holdout"
    if args.tables_only:
        suffix += "-tables"
    if args.decoder != "predictions":
        suffix += "-" + args.decoder
    if args.extended:
        suffix = "-extended-tables" if args.tables_only else "-extended"
    (ROOT / ("scores" + suffix + ".json")).write_text(output + "\n")
    print(output)
    if args.check and failures:
        raise SystemExit("\n".join(failures))


if __name__ == "__main__":
    main()
