"""Cross-fit the span ranker by article on development data, never replay labels."""
import json
import sys
from statistics import median, quantiles
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from evidence931 import vectors
from fit923 import norm
from evidence933 import report_features, reader_signals, tier_probability
from precision926 import predict
from fit926 import logistic
from fit927 import history, load
from precision927 import domain
from precision928 import decide928
from verify import Verifier


def confirmation_counts(ed,primary_only=False):
    """Reproduce the sentence-confirmation table using only 925 development."""
    from evidence933 import sentence_votes
    from precision927 import evidence_unit
    roots = {"std":".build/921","pro":".build/922/proModels"}
    other = "std" if ed=="pro" else "pro"
    peers = {r["key"]:r["reader"] for r in history(other)}
    excluded = set(load("questions926.json"))
    if not peers or excluded.intersection(peers):
        raise ValueError("Invalid development split")
    v = Verifier(roots[ed])
    v.models["secondary"] = Verifier(roots[other]).models["qa"]
    counts = [[0]*4 for _ in range(2)]
    for r in history(ed):
        primary,peer = r["reader"],peers[r["key"]]
        span = primary["span"]
        line,_ = evidence_unit(r["q"],r["context"],span)
        if not span or line==r["context"] or primary["margin"]<=0:
            continue
        agrees = peer["margin"]>0 and norm(peer["span"])==norm(span)
        offset = 0 if norm(span) in map(norm,r["gold"]) else 2
        row = counts[int(agrees)]
        row[offset] += int(sentence_votes(v,r["q"],line,span)==(True,not primary_only))
        row[offset+1] += 1
    return tuple(map(tuple,counts))


def collect(ed):
    excluded = set(load("questions926.json"))
    rows = list(history(ed))
    if not rows or any(r["key"] in excluded for r in rows):
        raise ValueError("Invalid development split")
    peer = "std" if ed == "pro" else "pro"
    peers = {r["key"]:r["reader"] for r in history(peer)}
    v = Verifier(".build/921" if ed == "std" else ".build/922/proModels", ".build/ranker92")
    fit = load(f"confidence927-{ed}.json")
    gate = load("verifier928-pro.json" if ed == "pro" else "answerability928-std.json")
    examples = []
    for r in rows:
        r["gold"] = {norm(g) for g in r["gold"]}
        r["domain"] = domain(r["q"],False)
        for span,x in vectors(r["q"],r["context"],r["proposal"],r["reader"]):
            examples.append((r["group"] % 5, r["domain"], x, int(norm(span) in r["gold"])))
    data = []
    for fold in range(5):
        profiles = load(f"span933-{ed}.json")
        for name in ("general","numeric"):
            profiles[name].pop("report",None)
            profiles[name]["rank"] = logistic([(x,y) for f,k,x,y in examples if f!=fold and k==name],4)
        for r in rows:
            if r["group"] % 5 != fold:
                continue
            other = peers[r["key"]]
            result = decide928(v,r["q"],[r["context"]],r["proposal"],fit,gate,
                               reader=r["reader"],second=other,profiles=profiles,strict30=True)
            if not result["answer"] or result["category"]=="Corrected":
                continue
            signals = {k:result[k] for k in ("confidence","answerability","margin","support","opposition","relevance","generated")}
            signals.update(reader_signals(r["reader"],other,result["answer"]))
            data.append(dict(group=r["group"],domain=r["domain"],signals=signals,
                             correct=int(norm(result["answer"]) in r["gold"])))
        print(ed,fold,len(data),flush=True)
    Path(f".build/933/calibration-{ed}.json").write_text(json.dumps(data))


def robust_intercept(weights, pairs):
    # Keep the pooled slopes. Estimate the offset for a typical article
    # fold rather than letting a single atypical fold move every forecast.
    residuals = []
    offsets = []
    for fold in sorted({k for k,_,_ in pairs}):
        rows = [(x[:len(weights)],y) for k,x,y in pairs if k == fold]
        residuals.append(sum(predict(weights,x)-y for x,y in rows)/len(rows))
        low,high = -4.,4.
        for _ in range(24):
            mid = (low+high)/2
            trial = [weights[0]+mid,*weights[1:]]
            if sum(predict(trial,x)-y for x,y in rows) < 0:
                low = mid
            else:
                high = mid
        offsets.append((low+high)/2)
    # Tukey fences on mean forecast errors. Only correct one-sided
    # outliers: opposing tails do not establish a directional bias.
    q1,_,q3 = quantiles(residuals,method="inclusive")
    fence = 1.5*(q3-q1)
    if (min(residuals) < q1-fence) == (max(residuals) > q3+fence):
        return weights, "pooled"
    return [weights[0]+median(offsets),*weights[1:]], "median-fold"


def typical_precision(articles):
    import numpy as np
    # A single miss moves precision by more than the entire high tier
    # for articles with fewer than ten questions. Use those for the main
    # fit, but not as independent estimates of high-tier reliability.
    rates = [sum(y for _,y in rows)/len(rows) for rows in articles.values() if len(rows)>=10]
    if len(rates)<5:
        return median(sum(y for _,y in rows)/len(rows) for rows in articles.values())
    samples = np.random.default_rng(933).choice(rates,(10000,len(rates)))
    return float(np.median(samples,axis=1).mean())


def article_offsets(data,pairs,weights):
    # Target a typical article, not a typical question from a long article.
    # Estimate each tier independently so the high-confidence set is fixed.
    tiers = [{},{}]
    for row,(_,x,y) in zip(data,pairs,strict=True):
        p = predict(weights,x)
        tiers[int(p>=.9)].setdefault(row["group"],[]).append((p,y))
    result = []
    for high,articles in enumerate(tiers):
        if not articles:
            raise ValueError("No samples for confidence tier")
        if high:
            # Near the ceiling many short articles have no observed errors.
            # Estimate typical precision before mapping it to bounded odds,
            # rather than aggregating saturated per-article logit shifts.
            target = typical_precision(articles)
            forecasts = [p for rows in articles.values() for p,_ in rows]
            lo,hi = -4.,4.
            for _ in range(24):
                mid = (lo+hi)/2
                if sum(tier_probability(p,mid) for p in forecasts)<target*len(forecasts):
                    lo = mid
                else:
                    hi = mid
            result.append((lo+hi)/2)
            continue
        estimates = []
        for rows in articles.values():
            lo,hi = -4.,4.
            for _ in range(24):
                mid = (lo+hi)/2
                if sum(tier_probability(p,mid)-y for p,y in rows)<0:
                    lo = mid
                else:
                    hi = mid
            estimates.append((lo+hi)/2)
        result.append(median(estimates))
    return result


def fit(ed):
    data = load(f".build/933/calibration-{ed}.json")
    pairs = [(r["group"] % 5,report_features(r["signals"], r["domain"]=="numeric",r["signals"]["peer"]),
              r["correct"]) for r in data]
    if any(len(x)!=14 for _,x,_ in pairs):
        raise ValueError("Recollect reader competition signals")
    if {k for k,_,_ in pairs} != set(range(5)):
        raise ValueError("Incomplete article folds")
    # Evaluate reliability on out-of-article predictions, alongside Brier
    # loss. Require both readers' candidate margins in the new profile.
    trials = []
    for penalty in (.5,2,8,32):
        residuals = []
        bins = [0.] * 10
        for fold in range(5):
            weights = logistic([(x,y) for k,x,y in pairs if k!=fold], penalty)
            for k,x,y in pairs:
                if k == fold:
                    p = predict(weights,x)
                    bins[min(9,int(10*p))] += p-y
                    residuals.append((p-y)**2)
        brier = sum(residuals)/len(pairs)
        ece = sum(map(abs,bins))/len(pairs)
        trials.append((brier+ece,penalty,brier,ece))
    _,best,brier,ece = min(trials)
    weights = logistic([(x,y) for _,x,y in pairs],best)
    weights,offset = robust_intercept(weights,pairs)
    path = Path(f"span933-{ed}.json")
    profiles = load(path)
    offsets = article_offsets(data,pairs,weights)
    if ed == "pro":
        # Keep Pro's lower tier on its existing pooled reporting scale.
        offsets[0] = 0.
    for name in ("general","numeric"):
        profiles[name]["report"] = dict(weights=weights,examples=len(pairs),penalty=best,selectionBrier=brier,selectionECE=ece,offset=offset)
        profiles[name]["report"]["tierOffsets"] = offsets
    print(ed,offset,min(trials))
    path.write_text(json.dumps(profiles,indent=2)+"\n")


if __name__ == "__main__":
    if "--confirm" in sys.argv:
        from evidence933 import CONFIRMATION, PRO_PRIMARY_ONLY
        single = "--primary-only" in sys.argv
        counts = confirmation_counts(sys.argv[1],single)
        print(counts)
        if single:
            sys.exit(0 if sys.argv[1]=="pro" and counts[0]==PRO_PRIMARY_ONLY else 1)
        sys.exit(0 if counts == CONFIRMATION[sys.argv[1]] else 1)
    if "--fit" not in sys.argv:
        collect(sys.argv[1])
    fit(sys.argv[1])
