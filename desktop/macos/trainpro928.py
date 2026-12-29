"""Fit only on 925 development IDs. Keep regression examples out of model selection."""
import csv
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit923 import norm
from fit926 import logistic
from fit927 import history, load
from precision926 import predict
from precision927 import boundary, evidence_unit, NEG
from precision928 import admissible
from premise928 import pro_screen
from arbitrate import words
from pro928 import keep_prior, probe
from verify import Verifier

CACHE = Path(".build/928/pro-development.jsonl")


def cache():
    v = Verifier(".build/922/proModels", ".build/ranker92")
    excluded = set(load("questions926.json"))
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    with CACHE.with_suffix(".tmp").open("w") as out:
        for i, row in enumerate(history("pro"), 1):
            if row["key"] in excluded:
                raise ValueError("Overlap with paired regression")
            q, t, g, reader = (row[k] for k in ("q", "context", "proposal", "reader"))
            gold = {norm(a) for a in row["gold"]}
            span, _ = boundary(q, t, reader, g)
            features = probe(v, q, t, g, reader, span) if span and reader["margin"] >= -4 else None
            entry = dict(id=row["key"], group=row["group"], yes=bool(gold), x=features,
                         correct=bool(span and norm(span) in gold))
            print(json.dumps(entry, allow_nan=False), file=out)
            if i % 250 == 0:
                print("Development", i, flush=True)
                out.flush()
    CACHE.with_suffix(".tmp").replace(CACHE)


def dataset():
    pin = "349b7d91a76362cc1f7f6871ef16b424237857f6c3b547102b247101b7236806"
    if hashlib.sha256(Path("questions925.json").read_bytes()).hexdigest() != pin:
        raise ValueError("Unexpected development questions")
    rows = [json.loads(s) for s in CACHE.read_text().splitlines()]
    ids = [r["id"] for r in rows]
    if ids != load("questions925.json") or set(ids) & set(load("questions926.json")):
        raise ValueError("Unpaired or overlapping development examples")
    # Preserve decisions before M2 edits: rerunning the current code would change the baseline.
    prior = Path("prior928-pro.csv")
    if hashlib.sha256(prior.read_bytes()).hexdigest() != "5fec1eeceac92a2a1db5c60c56637637f1e2f1700a783750971fb555d0fad88a":
        raise ValueError("Expected the original development decisions")
    with prior.open() as f:
        decisions = list(csv.DictReader(f))
    for r, raw, old in zip(rows, history("pro"), decisions, strict=True):
        q, t, draft, pred = (raw[k] for k in ("q", "context", "proposal", "reader"))
        if r["group"] != raw["group"] or raw["key"] != r["id"] or old["id"] != r["id"]:
            raise ValueError("Mismatched article")
        r.update(returned=old["returned"] == "1", exact=old["exact"] == "1")
        span, _ = boundary(q, t, pred, draft)
        sentence, _ = evidence_unit(q, t, span)
        x = r["x"]
        gold = {norm(a) for a in raw["gold"]}
        if (r["yes"] != bool(gold) or r["correct"] != bool(span and norm(span) in gold)
                or bool(x) != bool(span and pred["margin"] >= -4)):
            raise ValueError("Stale candidate cache")
        r["eligible"] = bool(x and not pro_screen(q, t) and not admissible(q, t, span)
                             and not (not x["draft"] and x["conflict"] > .5 and x["nearby_support"] < .5)
                             and not (x["quoted_conflict"] > .9 and words(sentence) & NEG and not words(q) & NEG))
    if len(rows) != 3000 or sum(r["yes"] for r in rows) != 1500:
        raise ValueError("Expected balanced development labels")
    return rows


def evaluate(rows, fields):
    def vector(r):
        return [r["x"][name] for name in fields]

    def fit(subset):
        samples = []
        for r in subset:
            if r["x"]:
                hard = r["returned"] and not r["yes"]
                samples.extend([(vector(r), int(r["yes"]))] * (2 if hard else 1))
        return logistic(samples, 10)

    for fold in range(5):
        weights = fit([r for r in rows if r["group"] % 5 != fold])
        for r in rows:
            if r["group"] % 5 == fold:
                r["score"] = predict(weights, vector(r)) if r["eligible"] else 0.
    options = []
    before = (sum(r["exact"] for r in rows), sum(r["yes"] and r["returned"] for r in rows),
              sum(not r["yes"] and not r["returned"] for r in rows))
    # On 1,500 answerable examples reserve 0.5 points for variability.
    for pct in range(5, 96):
        kept = [r for r in rows if r["score"] >= pct / 100]
        exact = sum(r["correct"] for r in kept)
        attempts = sum(r["yes"] for r in kept)
        refusals = 1500 - (len(kept) - attempts)
        if exact >= before[0] + 8 and attempts >= before[1] + 8 and refusals > before[2]:
            options.append((refusals, exact, attempts, pct))
    if not options:
        return None
    refused, exact, attempts, pct = max(options)
    return dict(edition="pro", secondary=False, fields=fields, weights=fit(rows), cutoff=pct / 100,
                before=before, after=(exact, attempts, refused))


def guarded(rows, model):
    return [r for r in rows if r["eligible"] and
            (r["score"] >= model["cutoff"] or keep_prior(r["x"], model["prior"]))]


def verify_outcomes(rows, model, label="Out-of-fold development"):
    held = guarded(rows, model)
    results = [sum(r["correct"] for r in held), sum(r["yes"] for r in held),
               1500 - sum(not r["yes"] for r in held)]
    print(label, results)
    if any(a < b + margin for a, b, margin in zip(results, model["before"], (8, 8, 1), strict=True)):
        raise ValueError("Protected verifier did not improve all development checks")
    return results


def train():
    rows = dataset()
    if "--check" in sys.argv:
        # Reapply the frozen cutoff even if later premise checks change the optimum.
        fixed = load("verifier928-pro.json")
        current = evaluate(rows, fixed["fields"])
        if current is None or current["weights"] != fixed["weights"] or list(current["before"]) != fixed["before"]:
            raise ValueError("Unreproducible profile or prior baseline")
        verify_outcomes(rows, fixed)
        # Compare the actual frozen verifier to its preceding development
        # decisions separately from the out-of-fold model-selection check.
        for r in rows:
            if r["eligible"]:
                r["score"] = predict(fixed["weights"], [r["x"][k] for k in fixed["fields"]])
        current = verify_outcomes(rows, fixed, "Frozen development")
        if any(a < b for a, b in zip(current, (1187, 1338, 1413), strict=True)):
            raise ValueError("Development regression versus the fragment and qualifier checks")
        return
    base = ["bias", "margin", "draft", "agreement", "conflict", "quoted_conflict"]
    contrast = ["relevance", "delta"]
    focus = ["focused", "same"]
    context = ["supporting", "quoted_support", "nearby_support", "nearby_conflict"]
    candidates = []
    for additions in (contrast, contrast + focus, contrast + context[:2], contrast + focus + context):
        result = evaluate(rows, base + additions)
        print(additions, (result["before"], result["after"], result["cutoff"]) if result else "no feasible cutoff")
        if result:
            candidates.append(result)
    if not candidates:
        raise ValueError("Pro verifier failed the development guardrails")
    best = max(candidates, key=lambda p: (p["after"][2], p["after"][0], -len(p["fields"])))
    # Re-evaluate the complete fallback path using held-out predictions for the new model.
    evaluate(rows, best["fields"])
    prior = load("answerability928-pro.json")
    best["prior"] = {key: prior[key] for key in ("weights", "cutoff")}
    best["protected"] = verify_outcomes(rows, best)
    CACHE.with_name("candidate-pro.json").write_text(json.dumps(best, indent=2) + "\n")


if __name__ == "__main__":
    if "--cache" in sys.argv:
        cache()
    else:
        train()
