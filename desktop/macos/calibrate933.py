"""Offline evidence-conditioned Pro reporting. Never rank or accept using this score."""
import csv
import hashlib
import json
import math
import sys
from collections import defaultdict
from statistics import mean

import blend933
import ceiling933
import draftgate933
import guard933
import holdout933
import reference933
import release933
import weak933
from support933 import ROOT,digest,key,load,BASE,signals,frozen,audit_splits

PINS = {
    "0":"572bd81c9b0c9213f70392877def331dc1a85eaa57654f8a5ef3232b7a19e0b8",
    "1":"56dc7a2e3c5d4b25e70fb996e45245733d9a0aab4798156213cd719c1543e470",
    "2":"0891401933138aeafbb974151c08d468c29ad2a8422c1e0c9efcfdead2cc5f66",
    "3":"fd8152c8328058bc526ec216975e64da212744b2c19a42b5b42e7e4207ae9a50",
    "4":"9e36fd0ddc269b4c7815e3a03ff110c076f7f75a15764544957c32a4d3742a6f",
    "5":"bc999715702e803fff665ad2edacb8b9129e20abf551b7b48153fb3e3b0ada57",
    "925":"14e603968b61cfd975382b8ba267680181c2dddc5ebea900430fb623ce3920b1",
    "926":"8ee17e4f773d26cb3b96942d0f6ad46d5a54568b032c1727ff54be62eb5ccaab",
    "development":"db793c9cf6e90091ba8b74f99b2d25940429e9f1c308bd7598d78afe18e38a64",
    "validation":"94a82d406bab58d40793ec36d96deb333061904ff674b617242e5a84f64ac44d",
    "weak-reference":"761d73f89cbad6a743d2196d975229fb210d8d1717e9a6b921bd50faceb96ccf",
    "weak-narrative":"eb2830e0feedd6e0a90d3ed62e7682d2ffa5efde15a90b1da0ece0a6e46b215d",
}


def cache(name):
    raw = (ROOT/f"support-{name}.jsonl").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=PINS[name]:
        raise ValueError("Changed support evidence")
    rows = [json.loads(line) for line in raw.splitlines()]
    if len({r["id"] for r in rows})!=len(rows):
        raise ValueError("Duplicate evidence")
    return {r["id"]:r for r in rows}


def lookup(row,features):
    f = features.get(row["id"])
    if f is None:
        return None
    if row["answer"]!=f["answer"] or not math.isclose(row["confidence"],f["p"],abs_tol=1e-9):
        raise ValueError("Mismatched evidence and prediction")
    return f["x"]


def gate_scores():
    return blend933.checked(ROOT/"support-gate.json",
        "bc534337bc5049d99803de00dd6d6b35e85b11fd43a6dcd54d1cdf6f21455b1b")


def weak_batch(domain,split):
    guard,low = ceiling933.batch(domain,split)
    scores = gate_scores()
    return guard,low,[dict(r,confidence=scores.get(r["id"],r["confidence"])) for r in low]


def training():
    # Exclude duplicate question text even when two IDs have different labels.
    blocked = set(replay_questions())
    scores = gate_scores()
    rows = [dict(r,p=scores[r["id"]]) for r in cache("925").values() if r["query"] not in blocked]
    for domain,data in blend933.snapshots("development").items():
        for name,batch in (("development",data),("weak-"+domain,weak_batch(domain,"development"))):
            evidence = cache(name)
            for r,high in zip(*batch[1:],strict=True):
                _,p = blend933.pair(r,high)
                x = lookup(r,evidence)
                if x is not None:
                    rows.append(dict(document=r["document"],x=x,y=r["exact"],p=p))
    return rows


def replay_questions():
    ids = set(load("questions926.json"))
    for article in load(BASE/"dev-v2.0.json")["data"]:
        for page in article["paragraphs"]:
            for q in page["qas"]:
                if q["id"] in ids:
                    yield digest(key(q["question"]))


def stratum(x):
    if not all(math.isfinite(value) for value in x.values()):
        raise ValueError("Invalid evidence")
    flags = ["isolated","draft_match","full0_match","full1_match","local0_match","local1_match"]
    if any(x[k] not in (0,1) for k in flags):
        raise ValueError("Invalid reader vote")
    if not x["isolated"]:
        return None
    votes = int(x["draft_match"]+x["full0_match"]+x["full1_match"])
    if (max(x["local0_gap"],x["local1_gap"])<0
            and min(x["conflict"],x["quoted_conflict"])>.5):
        return f"conflict:{votes}"
    if x["relevance"]>0 and x["local0_match"] and x["local1_match"]:
        return f"support:{votes}"
    return None


def fit(rows):
    # One vote per document per evidence stratum. Wilson-style shrinkage
    # is a heuristic here: documents can have fractional exact rates.
    groups = defaultdict(lambda:defaultdict(list))
    for row in rows:
        if not row["document"] or row["y"] not in (0,1):
            raise ValueError("Invalid development label or group")
        name = stratum(row["x"])
        if name:
            groups[name][row["document"]].append(row["y"])
    model = {}
    z = 1.96
    for name,items in groups.items():
        n = len(items)
        if n<5:
            continue
        p = mean(map(mean,items.values()))
        width = z*math.sqrt(n*p*(1-p)+z*z/4)
        signed = -width if name.startswith("support:") else width
        model[name] = dict(documents=n,bound=(n*p+z*z/2+signed)/(n+z*z))
    return model


def forecast(p,x,model):
    if not 0<=p<=1:
        raise ValueError("Invalid confidence")
    if x is None or p>=.9:
        return p
    name = stratum(x)
    if name not in model:
        return p
    bound = model[name]["bound"]
    if not 0<=bound<=1:
        raise ValueError("Invalid calibration bound")
    if name.startswith("support:"):
        return min(math.nextafter(.9,0.),max(p,bound))
    return min(p,bound)


def calibrated(decision,v,q,text,draft,primary,peer,model):
    """Run only after final selection by the Pro draft gate."""
    if not decision["answer"] or decision["confidence"]>=.9 or not draft or draft not in text:
        return decision
    x = signals(v,q,text,draft,primary,peer,decision)
    return dict(decision,confidence=forecast(decision["confidence"],x,model))


def train():
    rows = training()
    groups = sorted({r["document"] for r in rows})
    if len(groups)<5:
        raise ValueError("Insufficient development documents")
    folds = {g:i%5 for i,g in enumerate(groups)}
    losses = []
    for i in range(5):
        model = fit([r for r in rows if folds[r["document"]]!=i])
        for r in rows:
            if folds[r["document"]]==i:
                q = forecast(r["p"],r["x"],model)
                losses.append(((r["p"]-r["y"])**2,(q-r["y"])**2))
    baseline,candidate = map(mean,zip(*losses))
    print(len(rows),"development rows,",len(groups),"documents, grouped Brier",baseline,candidate)
    return fit(rows),candidate<=baseline


def paired_score(p,q,x,model):
    return forecast(q,x,model)


def adjusted(results,features,model,score=paired_score):
    new = []
    for guard,low,high in zip(*results,strict=True):
        if guard["id"]!=low["id"]:
            raise ValueError("Changed guard order")
        p,q = blend933.pair(low,high)
        x = lookup(low,features)
        if x is None and p!=q:
            raise ValueError("Missing evidence for draft-gate lift")
        if x is not None and (not low["answer"] or p>=.9):
            raise ValueError("Unexpected evidence for protected decision")
        new.append(dict(high,confidence=score(p,q,x,model)))
    return new


def replay(model,*,revision="support",score=paired_score):
    if revision not in ("support","interval"):
        raise ValueError("Unknown evidence trial")
    inputs = []
    for name,pin in (
        ("fallback","0e25b8ea06252df956fb22bb729019db4b5268cc16c1b902315a8de348865076"),
        ("transfer","31d6fa15a904b3d645960f8b99667c49bed15e3ef758d9455f711f8fec681e7c")):
        source = ROOT/f"{name}-pro.csv"
        if hashlib.sha256(source.read_bytes()).hexdigest()!=pin:
            raise ValueError("Changed replay forecasts")
        inputs.append(release933.rows(source))
    evidence = cache("926")
    out = ROOT/f"{revision}-pro.csv"
    changes = 0
    with out.with_suffix(".tmp").open("w",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=list(inputs[0][0]),lineterminator="\n")
        writer.writeheader()
        for low,high in zip(*inputs,strict=True):
            p,q = blend933.pair(low,high)
            row = evidence.pop(low["id"],None)
            if row is None and p!=q:
                raise ValueError("Missing replay evidence")
            if row and (low["refused"]!="0" or not math.isclose(p,row["p"],abs_tol=1e-9)):
                raise ValueError("Mismatched replay evidence")
            value = score(p,q,row["x"] if row else None,model)
            changes += value!=q
            writer.writerow(dict(high,confidence=value))
        if evidence:
            raise ValueError("Unmatched replay evidence")
    out.with_suffix(".tmp").replace(out)
    print("Replay forecasts changed from draft gate",changes)
    return release933.compare("pro","933","933",p0=True,review=True,recovery=True,
                              scope=True,document=True,anchor=True,consistency=True,guard=True,
                              focus=True,boundary=True,revision=revision)


def verify_replay(model,*,trial=None):
    # The replay CSV has outcome flags but no literal spans. Independently
    # check the trial reader path against the frozen answer fingerprints.
    v,predict = weak933.engine()
    evidence = cache("926")
    file = "support-pro.csv" if trial is None else "interval-pro.csv"
    scores = {r["id"]:float(r["confidence"]) for r in release933.rows(ROOT/file)}
    count = 0
    for k,q,text,title,draft,a,b,_,_ in frozen("926"):
        old = predict(q,text,title,a,b,draft,draftgate933)
        if trial is None:
            new = calibrated(old,v,q,text,draft,a,b,model)
        else:
            new = predict(q,text,title,a,b,draft,trial)
        if (digest(new["answer"])!=evidence.pop(k)["answer"]
                or new!=dict(old,confidence=scores[k])):
            raise ValueError("Live Pro result does not match paired replay")
        count+=1
        if count%100==0:
            print("Verified literal answers",count,flush=True)
    if evidence:
        raise ValueError("Incomplete literal replay")
    print("Verified literal answers and forecasts",count)


def evaluate(label,results,features,model):
    candidate = adjusted(results,features,model)
    passed = True
    for name,base in zip(("guard","fallback","transfer"),results,strict=True):
        print("batch",label,"vs",name)
        ok = holdout933.compare((base,candidate))
        print("result",label,name,ok)
        passed &= ok
    return passed


def check(model):
    passed = replay(model)
    print("result replay",passed)
    for name in [*map(str,range(len(reference933.FROZEN))),"validation"]:
        features = cache(name)
        for domain,results in blend933.snapshots(name).items():
            passed &= evaluate(name+" "+domain,results,features,model)
    for domain in ("reference","narrative"):
        results = weak_batch(domain,"validation")
        new = adjusted(results,cache("weak-"+domain),model)
        ok = ceiling933.compare_targeted(results[:2],new)
        print("result targeted",domain,ok)
        passed &= ok
    passed &= evaluate("science",*science_results(),model)
    return passed


def science_results():
    results,rows = blend933.checked(ROOT/"support-science-results.json",
        "28eaeb98bef3b6c4d998910d865f19f9c6ae52f37c7f69b3e7d87d57da88451e")
    features = {r["id"]:r for r in rows}
    if len(features)!=len(rows) or len({r["id"] for r in results[0]})!=200:
        raise ValueError("Incomplete or duplicate science data")
    return results,features


if __name__=="__main__":
    if sys.argv[1:] not in (["--fit"],["--drafts"],["--checkpoint"],["--verify-replay"]):
        sys.exit("Expected --fit, --drafts, --verify-replay or --checkpoint")
    model,passed = train()
    print("Development profile",json.dumps(model,sort_keys=True))
    print("result development",passed)
    if "--fit" in sys.argv:
        sys.exit(0)
    if "--verify-replay" in sys.argv:
        ok = replay(model)
        verify_replay(model)
        sys.exit(0 if ok else 1)
    passed &= check(model)
    if "--checkpoint" in sys.argv:
        audit_splits()
        verify_replay(model)
        passed &= reference933.reader_checkpoint((guard933,draftgate933))
    sys.exit(0 if passed else 1)
