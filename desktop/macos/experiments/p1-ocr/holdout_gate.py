"""Score the two remaining paper-disjoint splits, never train or select a draft."""

import argparse
import hashlib
import json
from pathlib import Path

import modern
from checkpoint import cohorts
from multiline import reconcile
from score import DATA, ROOT, compare, math_hits, select
from structure_review import recover

SERIALIZER = "2179955051494352f07d7961330d1d04a23964fae5120a010116118b56b4fd85"


def splits():
    used = [(p, refs) for pages in cohorts().values() for p, refs in pages]
    urls = {ref["url"] for _, refs in used for ref in refs}
    names = {Path(p).name.split("_pg")[0] for p, _ in used}
    chosen = []
    for path, refs in select("arxiv_math")[48:]:
        name = Path(path).name
        paper = name.split("_pg")[0]
        if len(refs) != 1 or paper in names or refs[0]["url"] in urls:
            raise ValueError(f"Changed or overlapping holdout: {name}")
        names.add(paper)
        urls.add(refs[0]["url"])
        chosen.append(("math-blind/"+name, refs))
    if len(chosen) != 57:
        raise ValueError("Holdout coverage changed")
    return {"blind-a": chosen[:28], "blind-b": chosen[28:]}


def evaluate(groups):
    if hashlib.sha256(Path(modern.__file__).read_bytes()).hexdigest() != SERIALIZER:
        raise ValueError("Modern serialization changed since holdout selection")
    seen = {hashlib.sha256((DATA/p).read_bytes()).hexdigest()
            for pages in cohorts().values() for p, _ in pages}
    results = {}
    for name, pages in groups.items():
        prior, trial, evidence = set(), set(), []
        for pdf, refs in pages:
            digest = hashlib.sha256((DATA/pdf).read_bytes()).hexdigest()
            source = json.loads((ROOT/"input"/(pdf+".json")).read_bytes())
            if digest in seen or digest != source["digest"]:
                raise ValueError(f"Duplicate or mismatched PDF: {pdf}")
            seen.add(digest)
            _, before, _ = recover(pdf, reconcile)
            after = [modern.serialize(text) for text in before]
            a, b = math_hits(refs, before), math_hits(refs, after)
            prior.update(a)
            trial.update(b)
            changes = [dict(index=i, before=x, after=y)
                       for i, (x, y) in enumerate(zip(before, after, strict=True)) if x != y]
            evidence.append(dict(pdf=pdf, digest=digest, drafts=len(before),
                                 exact=compare(a, b), changes=changes))
        results[name] = dict(total=len(pages), exact=compare(prior, trial), pages=evidence)
    return results


def blockers(results):
    reasons = []
    for name, result in results.items():
        if result["exact"]["lost"]:
            reasons.append(f"{name}: lost exact expressions")
    if not any(result["exact"]["gained"] for result in results.values()):
        reasons.append("No additional exact match on fresh documents")
    return reasons


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    groups = splits()
    if args.list:
        print("\n".join(Path(pdf).name for pages in groups.values() for pdf, _ in pages))
    else:
        scores = evaluate(groups)
        for name, score in scores.items():
            print(name, score["total"], score["exact"])
        failures = blockers(scores)
        report = dict(splits=scores, serializer=SERIALIZER, blockers=failures, review_only=True)
        (ROOT/"holdout-checkpoint.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
        if failures and args.check:
            raise SystemExit("\n".join(failures))
