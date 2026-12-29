"""Source-disjoint borderless test. Keep page detection and supplied regions separate."""

import hashlib
import json
from bisect import bisect_right
from pathlib import Path

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from independent_cells import render
from open_layout import distinct_rows, model_shape, pair_region
from predict import Tables, boxes, crop_box, grid
from row_context import measure


def infer(model, pdf, region, *, wrapped=False):
    path = ROOT/"input"/"natural"/(pdf+".json")
    page, key = load_page(path)
    primary = Image.open(path.with_suffix(".png")).convert("RGB")
    other = render("natural/"+pdf, primary.size)
    factor = max(primary.size)/1300
    target = [round(x*factor) for x in region]
    result = dict(pdf=pdf, fingerprint=key, digest=page["digest"], scale=factor, bounds=target)
    detected = model(primary, page)
    result["detections"] = detected["detections"]
    automatic = detected["detections"]

    def propose(bounds, count=None):
        if bounds is None:
            return None
        area = crop_box(primary, bounds, 20)
        objects = list(boxes(model.structure, primary.crop(area)))
        withheld = []
        if count:
            objects, withheld = distinct_rows(objects, area, page)
        proposal = grid(objects, page["tokens"], area)
        if not proposal or (count and (len(proposal) != count or len(proposal[0]) != 2)):
            return None
        for i in withheld:
            proposal[i] = [None]*len(proposal[i])
        shape = model_shape(objects, area)
        trial = measure(page, proposal, primary.convert("L"), other, shape, allow_pair=True)
        return dict(shape=shape, positions=trial["positions"], withheld_rows=[i+1 for i in withheld])

    result["automatic"] = propose(automatic[0] if len(automatic) == 1 else None)
    # Separate development run. No use of the reference region to find or
    # trim the proposed box; require both renderers and a new model grid.
    result["refined"] = result["automatic"]
    if len(automatic) == 1 and not (result["automatic"] or {}).get("positions"):
        bounds = crop_box(primary, automatic[0], 36)
        a = pair_region(np.asarray(primary.convert("L")) < 165, bounds)
        b = pair_region(np.asarray(other.resize(primary.size, Image.Resampling.LANCZOS)) < 165, bounds)
        if a and b and a[1] == b[1] and all(abs(x-y) <= 5 for x, y in zip(a[0], b[0])):
            result["trimmed"] = a[0]
            result["track_count"] = a[1]
            result["refined"] = propose(a[0], a[1])
    if wrapped:
        from wrapped_cells import retry

        result["wrapped"] = retry(model.structure, primary, page, other, result)
    result["supplied"] = propose(target)
    return result


def score_positions(trial, source, scale):
    rows, cuts, centers = source["rows"], source["cuts"], source["centers"]
    total = sum(bool(value) for row in rows for value in row)
    if (len(rows) != len(centers) or any(len(row) != len(cuts)+1 for row in rows)
            or sorted(set(centers)) != centers or sorted(set(cuts)) != cuts):
        raise ValueError("Invalid visual reference")
    l, t, r, b = source["bounds"]
    breaks = [(a+z)/2 for a, z in zip(centers, centers[1:])]
    correct, errors = set(), []
    for position in trial["positions"] if trial else []:
        if not position["supported"]:
            continue
        token = position["token"]
        x0, y0, x1, y1 = token["box"]
        x, y = (x0+x1)/(2*scale), (y0+y1)/(2*scale)
        i, j = bisect_right(breaks, y), bisect_right(cuts, x)
        reference = rows[i][j]
        literal = token["text"]
        # The public attendance sheet needs exact checks, not a checked-in
        # copy of its participants' names.
        if isinstance(reference, dict):
            reference = reference["sha256"]
            literal = hashlib.sha256(literal.encode()).hexdigest()
        if (l <= x < r and t <= y < b and (i+1, j+1) == (position["row"], position["column"])
                and reference == literal and (i, j) not in correct):
            correct.add((i, j))
        else:
            errors.append(position)
    return dict(total=total, correct=len(correct), missed=total-len(correct), errors=errors)


def wrapped_blockers(report):
    reasons = []
    for mode, count in [("automatic", 0), ("supplied", 7), ("refined", 7)]:
        if report[mode] != dict(correct=count, total=111, errors=0):
            reasons.append(f"Changed {mode} control")
    for page in report["pages"]:
        def keys(mode):
            return {(p["row"], p["column"], p["token"]["text"])
                    for p in (page[mode] or {}).get("positions", []) if p["supported"]}
        if keys("refined") - keys("wrapped"):
            reasons.append(f"Lost prior placement: {page['pdf']}")
    if report["wrapped"]["errors"]:
        reasons.append("Disputed placements or literals against frozen references")
    if report["wrapped"]["total"] != 111 or report["wrapped"]["correct"] != 111:
        reasons.append("Incomplete exact coverage of the 111 occupied reference cells")
    if report["multiline"] < 2:
        reasons.append("Missing corroborated multiline entries")
    return reasons


def validate(groups, *, wrapped=False):
    from score import DATA, select

    sources = json.loads(Path(__file__).with_name("natural-review.json").read_bytes())
    urls = {ref["url"] for pages in groups.values() for _, refs in pages for ref in refs}
    seen = {hashlib.sha256((DATA/pdf).read_bytes()).hexdigest()
            for pages in groups.values() for pdf, _ in pages}
    pages = dict(select("table_tests", numeric=False))
    if len(sources) != 5 or sum(bool(v) for s in sources for row in s["rows"] for v in row) != 111:
        raise ValueError("Incomplete natural validation split")
    for source in sources:
        pdf = source["pdf"]
        digest = hashlib.sha256((DATA/"natural"/pdf).read_bytes()).hexdigest()
        original = {ref["url"] for ref in pages["tables/"+pdf]}
        if digest != source["digest"] or digest in seen or len(original) != 1 or original & urls:
            raise ValueError("Repeated or changed natural document")
        urls.update(original)
        seen.add(digest)

    model = Tables()
    results = []
    modes = ["automatic", "supplied", "refined"]
    if wrapped:
        modes.append("wrapped")
    for source in sources:
        result = infer(model, source["pdf"], source["bounds"], wrapped=wrapped)
        if result["digest"] != source["digest"]:
            raise ValueError("Exported a different document")
        for name in modes:
            result[name+"_score"] = score_positions(result[name], source, result["scale"])
        results.append(result)
        print(source["pdf"], result["automatic_score"]["correct"], result["supplied_score"]["correct"],
              result["refined_score"]["correct"], "/", result["automatic_score"]["total"], flush=True)
    report = dict(pages=results, review_only=True)
    for name in modes:
        scores = [p[name+"_score"] for p in results]
        report[name] = dict(correct=sum(s["correct"] for s in scores),
                            total=sum(s["total"] for s in scores), errors=sum(len(s["errors"]) for s in scores))
        print(name, report[name])
    if wrapped:
        report["multiline"] = sum(
            p["supported"] and len(p.get("lines", [])) > 1 and p not in page["wrapped_score"]["errors"]
            for page in results for p in (page["wrapped"] or {}).get("positions", []))
        report["blockers"] = wrapped_blockers(report)
        print("exact multiline", report["multiline"])
    output = "wrapped-checkpoint.json" if wrapped else "natural-retest.json"
    (ROOT/output).write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
    return report


if __name__ == "__main__":
    import argparse
    from checkpoint import cohorts

    parser = argparse.ArgumentParser()
    parser.add_argument("--wrapped", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if args.check and not args.wrapped:
        parser.error("--check requires --wrapped")
    report = validate(cohorts(), wrapped=args.wrapped)
    if args.check and report["blockers"]:
        raise SystemExit("\n".join(report["blockers"]))
