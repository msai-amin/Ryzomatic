"""Group-held-out calibration; never train on the replay questions."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit923 import norm
from fit926 import logistic
from fit927 import history, load
from precision928 import decide928
from verify import Verifier
from precision927 import domain
from precision926 import predict
from evidence931 import vectors


def train(ed):
    excluded = set(load("questions926.json"))
    heldout = []
    groups = {name: [[], []] for name in ("general", "numeric", "science")}
    for science, rows in [(False, history(ed)), (True, map(json.loads, Path(
            f".build/927/scholar-{ed}.jsonl").read_text().splitlines()))]:
        for r in rows:
            if r.get("key") in excluded:
                raise ValueError("Overlapping development question")
            q = r["q"]
            gold = {norm(g) for g in r["gold"]}
            options = [(x, int(norm(s) in gold)) for s, x in vectors(
                q, r["context"], r.get("proposal", ""), r["reader"])]
            if options and r["group"] % 5 == 0:
                heldout.append((science, r, gold))
            if options:
                groups[domain(q, science)][int(r["group"] % 5 == 0)].append(options)
    profiles = {}
    for name, (train_rows, held) in groups.items():
        w = logistic([row for items in train_rows for row in items], 4)
        profiles[name] = dict(rank=w, curve={"curve":1.}, train=len(train_rows))
    v = Verifier(".build/921" if ed == "std" else ".build/922/proModels", ".build/ranker92")
    v.models["secondary"] = Verifier(".build/921" if ed == "pro" else ".build/922/proModels").models["qa"]
    fit = load(f"confidence927-{ed}.json")
    gate = load("verifier928-pro.json" if ed == "pro" else "answerability928-std.json")
    samples = {name: [] for name in profiles}
    import math
    for science, r, gold in heldout:
        d = decide928(v,r["q"],[r["context"]],r.get("proposal",""),fit,gate,
                      reader=r["reader"],academic=[science],profiles=profiles,strict30=True)
        if d["answer"]:
            p = min(.999999, max(.000001, d["confidence"]))
            samples[domain(r["q"],science)].append(
                (r["group"], [1,math.log(p),-math.log(1-p), d["answerability"]],int(norm(d["answer"]) in gold)))
    for name, pairs in samples.items():
        # Only groups held out by the span ranker enter this model selection.
        def fit_curve(rows, penalty):
            c,a,b,w = logistic([(x,y) for _,x,y in rows], penalty)
            return [c,max(0,a),max(0,b),max(0,w)]

        folds = {group:i % 5 for i,group in enumerate(sorted({g for g,_,_ in pairs}))}
        def brier(penalty):
            errors = []
            for k in set(folds.values()):
                train = [r for r in pairs if folds[r[0]] != k]
                if not train:
                    return 1.
                weights = fit_curve(train, penalty)
                errors += [(predict(weights,x)-y)**2 for g,x,y in pairs if folds[g]==k]
            return sum(errors)/len(errors)
        losses = {k:brier(k) for k in (2, .5, 8, 16)}
        best = min(losses,key=losses.get)
        c,a,b,w = fit_curve(pairs, best)
        profiles[name].update(curve={"beta":[a,b,c],"support":w},calibration=len(pairs),
                              groups=len(folds),penalty=best,validationBrier=losses[best])
    Path(f"span933-{ed}.json").write_text(json.dumps(profiles, indent=2) + "\n")


if __name__ == "__main__":
    for edition in sys.argv[1:] or ("std", "pro"):
        train(edition)
