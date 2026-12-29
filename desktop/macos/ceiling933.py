"""Estimate a ceiling only for weak-answer boosts, not for newly selected spans."""
import csv
from collections import defaultdict
import hashlib
import json
import math
import sys

import blend933
import fallback933
import guard933
import holdout933
import reference933
import release933
from score928 import BASE,load
from weak933 import ROOT,engine

PINS = {
    "reference":{
        "development":"7f74545478db3a25c11f81b3c71253bb0c24d0fa9999073cfe13b6023bdb36fb",
        "validation":"31968d3e3345578044a8ba0eafebc9cfae20621f588c036af35cd4eb04a6af54",
    },
    "narrative":{
        "development":"54f0db9c087172d15524b3438b2e7ad9f5214e81ca50a84d5f5749ef6d18e055",
        "validation":"184f595713fddcbe94fcd6d88f02e9ef48b9e2e65857525b46c5caf46904c587",
    },
}


def batch(domain,split):
    return blend933.checked(ROOT/f"weak-{domain}-{split}.json",PINS[domain][split])


def eligible(a,b):
    if a["id"]!=b["id"]:
        raise ValueError("Unpaired score")
    p,q = a["confidence"],b["confidence"]
    if not (0<=p<=1 and 0<=q<=1 and (p>=.9)==(q>=.9)):
        raise ValueError("Invalid forecast or tier change")
    return bool(a["answer"] and a["answer"]==b["answer"] and p<q<.7)


def stats(results):
    groups = defaultdict(list)
    for old,new in zip(*results[:2],strict=True):
        if eligible(old,new):
            if old["exact"]!=new["exact"] or old["document"]!=new["document"]:
                raise ValueError("Inconsistent weak-answer pair")
            groups[old["document"]].append(old["exact"])
    return {k:sum(values)/len(values) for k,values in groups.items()}


def fit(groups):
    # One vote per document. Shrink each small domain toward the pooled
    # add-one estimate with the eight-vote prior used by transfer933.
    pooled = {}
    for group in groups.values():
        if pooled.keys() & group.keys():
            raise ValueError("Document shared between domains")
        pooled.update(group)
    if len(pooled)<5:
        raise ValueError("Insufficient independent weak-answer documents")
    rate = (sum(pooled.values())+1)/(len(pooled)+2)
    return {k:(sum(g.values())+8*rate)/(len(g)+8) for k,g in groups.items()}


def profile():
    development = blend933.snapshots("development")
    groups = {}
    for domain in ("reference","narrative"):
        old = stats(development[domain])
        new = stats(batch(domain,"development"))
        if old.keys() & new.keys():
            raise ValueError("Repeated development document")
        groups[domain] = {**old,**new}
        print(domain,"eligible documents: previous",len(old),"targeted",len(new),
              "targeted exact mass",sum(new.values()))
    return fit(groups)


def adjust(old,new,cap):
    if not 0<=cap<=1:
        raise ValueError("Invalid ceiling")
    if not eligible(old,new):
        return new
    return dict(new,confidence=max(old["confidence"],min(new["confidence"],cap)))


def score(results,cap):
    return [adjust(a,b,cap) for a,b in zip(*results[:2],strict=True)]


def targeted(results,cap):
    return compare_targeted(results,score(results,cap))


def compare_targeted(results,new):
    # The targeted sample can contain no high-tier answers. Check exact
    # decisions and tier IDs directly; do not invent a precision denominator.
    guard,low = results
    for a,b in zip(guard,new,strict=True):
        if not 0<=b["confidence"]<=1 or (a["confidence"]>=.9)!=(b["confidence"]>=.9):
            raise ValueError("Changed weak-answer tier")
        if {k:v for k,v in a.items() if k!="confidence"}!={k:v for k,v in b.items() if k!="confidence"}:
            raise ValueError("Targeted decisions changed")
    groups = [[r for r in rows if r["answer"]] for rows in (guard,low,new)]
    count = len(stats(results))
    print("held-out weak documents",count,"answers",len(groups[0]))
    if not count or not groups[0]:
        return False
    passed = True
    for metric in (release933.ece,release933.brier):
        a,b,c = map(metric,groups)
        print(metric.__name__,"guard",a,"fallback",b,"candidate",c)
        passed &= c<=min(a,b)
    return passed


def check(caps):
    passed = replay(caps["reference"])
    for name in [*map(str,range(len(reference933.FROZEN))),"validation"]:
        for domain,results in blend933.snapshots(name).items():
            candidate = score(results,caps[domain])
            for label,base in zip(("guard","fallback"),results[:2]):
                print("batch",name,domain,"vs",label)
                passed &= holdout933.compare((base,candidate))
    for domain,cap in caps.items():
        print("targeted",domain)
        passed &= targeted(batch(domain,"validation"),cap)
    return passed


def replay(cap):
    # Recover literal identity for the changed forecasts. Equality of exact
    # labels in the frozen CSV does not imply that two answers were alike.
    inputs = []
    for name,pin in (
        ("guard","7bb1faf66cc654d525762249a36292afb801501f3a3839de3c24b832557b94cc"),
        ("fallback","0e25b8ea06252df956fb22bb729019db4b5268cc16c1b902315a8de348865076")):
        path = ROOT/f"{name}-pro.csv"
        if hashlib.sha256(path.read_bytes()).hexdigest()!=pin:
            raise ValueError("Changed forecast input")
        inputs.append(release933.rows(path))
    pages = [(a["title"].replace("_"," "),p) for a in load(BASE/"dev-v2.0.json")["data"]
             for p in a["paragraphs"]]
    drafts = load(BASE/"frozen/qwen3-8b.json")
    _,forecast = engine()
    out = ROOT/"ceiling-pro.csv"
    with (BASE/"paired-pro.jsonl").open() as left,(BASE/"paired-std.jsonl").open() as right, \
            out.with_suffix(".tmp").open("w",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=list(inputs[1][0]),lineterminator="\n")
        writer.writeheader()
        for g,r,d,x,y in zip(*inputs,drafts,left,right,strict=True):
            a,b = json.loads(x),json.loads(y)
            if not g["id"]==r["id"]==a["id"]==b["id"]==d["id"]:
                raise ValueError("Unpaired replay")
            if g["confidence"]!=r["confidence"]:
                title,page = pages[d["index"]]
                q = next(q["question"] for q in page["qas"] if q["id"]==d["id"])
                scores = []
                for trial,row in ((guard933,g),(fallback933,r)):
                    result = forecast(q[:800],page["context"][:1800],title,a["reader"],b["reader"],
                                      d.get("span",""),trial)
                    if not math.isclose(result["confidence"],float(row["confidence"]),abs_tol=1e-9):
                        raise ValueError("Replay no longer matches frozen forecast")
                    scores.append(dict(id=r["id"],answer=result["answer"],confidence=float(row["confidence"])))
                r = dict(r,confidence=adjust(*scores,cap)["confidence"])
            writer.writerow(r)
    out.with_suffix(".tmp").replace(out)
    return release933.compare("pro","933","933",p0=True,review=True,recovery=True,
                              scope=True,document=True,anchor=True,consistency=True,guard=True,
                              focus=True,boundary=True,revision="ceiling")


if __name__=="__main__":
    caps = profile()
    print("Development ceilings",caps,flush=True)
    if sys.argv[1:]==["--fit"]:
        sys.exit(0)
    passed = check(caps)
    if "--checkpoint" in sys.argv:
        passed &= reference933.reader_checkpoint((guard933,fallback933))
    sys.exit(0 if passed else 1)
