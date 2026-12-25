"""Train on historical development questions only. Never tune on the paired replay."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from answerability928 import signals
from fit923 import norm
from fit926 import logistic
from fit927 import history, load
from precision926 import predict
from precision927 import boundary, decide927, evidence_unit, NEG
from precision928 import admissible
from premise928 import preflight
from arbitrate import words
from verify import Verifier

ROOT = Path(".build/928")


def examples(ed):
    verifier = Verifier(".build/921" if ed == "std" else ".build/922/proModels")
    frozen = set(load("questions926.json"))
    fit = load(f"confidence927-{ed}.json")
    for row, other in zip(history(ed), history("pro" if ed == "std" else "std"), strict=True):
        if (row["key"] != other["key"] or row["q"] != other["q"]
                or row["context"] != other["context"] or row["key"] in frozen):
            raise ValueError("Regression question in development data")
        q, t, g, reader = (row[k] for k in ("q", "context", "proposal", "reader"))
        gold = {norm(s) for s in row["gold"]}
        before = decide927(verifier, q, [t], g, fit, reader=reader)
        span, _ = boundary(q, t, reader, g)
        second = other["reader"] if ed == "std" else None
        x = signals(verifier, q, t, g, reader, span, second) if span else None
        line, _ = evidence_unit(q, t, span)
        # Lock M1 to the basic premise screen; subsequent M2 vetoes are evaluated separately.
        eligible = bool(span and not preflight(q, t, extended=False) and not admissible(q, t, span, extended=False)
                        and not (x[5] > .90 and words(line) & NEG and not words(q) & NEG))
        yield dict(id=row["key"], group=row["group"], possible=bool(gold),
                   correct=bool(span and norm(span) in gold), x=x, eligible=eligible,
                   accepted=bool(before["answer"]), exact=bool(before["answer"] and norm(before["answer"]) in gold))


def cache(ed):
    ROOT.mkdir(parents=True, exist_ok=True)
    path = ROOT / f"development-{ed}.jsonl"
    with path.with_suffix(".tmp").open("w") as out:
        for n, row in enumerate(examples(ed), 1):
            print(json.dumps(row, allow_nan=False), file=out)
            if n % 500 == 0:
                print(ed, n, flush=True)
    path.with_suffix(".tmp").replace(path)


def threshold(rows):
    """Select a balanced operating point above both floors using out-of-fold scores."""
    exact = sum(r["exact"] for r in rows)
    attempts = sum(r["accepted"] and r["possible"] for r in rows)
    candidates = []
    for pct in range(5, 96):
        cutoff = pct / 100
        kept = [r for r in rows if r["prob"] >= cutoff]
        good = sum(r["correct"] for r in kept)
        covered = sum(r["possible"] for r in kept)
        bad = len(kept) - covered
        # Reserve half a point on 1,500 positives for sampling variation.
        if good >= exact + 8 and covered >= attempts + 8:
            candidates.append((good - bad, -bad, good, covered, cutoff))
    if not candidates:
        raise ValueError("No development cutoff satisfies both floors")
    _, bad, good, covered, cutoff = max(candidates)
    return dict(cutoff=cutoff, before=[exact, attempts, sum(r["accepted"] and not r["possible"] for r in rows)],
                after=[good, covered, -bad])


def train(ed):
    rows = [json.loads(line) for line in (ROOT / f"development-{ed}.jsonl").read_text().splitlines()]
    if [r["id"] for r in rows] != load("questions925.json") or len(rows) != 3000:
        raise ValueError("Incomplete historical reader run")
    if set(load("questions926.json")).intersection(r["id"] for r in rows):
        raise ValueError("Development questions overlap regression set")

    def fit(subset):
        data = []
        for r in subset:
            if not r["x"]:
                continue
            # Give plausible false answers additional weight, not additional votes at evaluation.
            hard = not r["possible"] and r["accepted"]
            data.extend([(r["x"], int(r["possible"]))] * (2 if hard else 1))
        return logistic(data, 10)

    for fold in range(5):
        weights = fit([r for r in rows if r["group"] % 5 != fold])
        for r in rows:
            if r["group"] % 5 == fold:
                r["prob"] = predict(weights, r["x"]) if r["eligible"] else 0
    result = threshold(rows)
    print(ed, "OOF exact, covered, false accepts:", result)
    profile = dict(edition=ed, secondary=ed=="std", weights=fit(rows), **result)
    Path(f"answerability928-{ed}.json").write_text(json.dumps(profile, indent=2) + "\n")


if __name__ == "__main__":
    ed = sys.argv[1]
    if ed not in ("std", "pro"):
        raise ValueError("Unknown edition")
    if "--cache" in sys.argv:
        cache(ed)
    else:
        train(ed)
