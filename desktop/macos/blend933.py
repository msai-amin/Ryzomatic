"""Post-selection Pro confidence fitting. No ranking or abstention changes."""
import csv
import hashlib
import json
import math
import sys
from functools import lru_cache

import draftgate933
import fallback933
import guard933
import holdout933
import reference933
import release933
from score928 import BASE,load,norm
from fresh933 import ROOT,digest,splits,target,overlapping_titles

MANIFEST = {
    "development":"ce093a2c30e980d7837b35940d5e50ce3e570860e82cc985b414411c5a7cd8ff",
    "validation":"9db80299b5cbe7c2f6b4cabff418bf72a6802a2873a19eb22812c8fac2b4f7d0",
}
DRAFTS = {
    "development":"06e3785d907c8015aa807e2e17600d22f49727f98bbe672d795194ecd5adba70",
    "validation":"041ea53a77df8395fb095679ba911e62dc6100dbbb6509429227652e905cdadf",
}


def checked(source,pin):
    raw = source.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=pin:
        raise ValueError(f"Changed calibration data: {source.name}")
    return json.loads(raw)


@lru_cache(maxsize=1)
def exclusions():
    return overlapping_titles()


def exclude_titles(name,results):
    # Generic reference titles also present in the historical plot archives.
    # Drop whole documents before fitting or measuring, regardless of labels.
    blocked = exclusions()[name]
    kept = [[r for r in rows if r["document"] not in blocked] for rows in results]
    if any(len(rows)-len(rest)!=4 for rows,rest in zip(results,kept)):
        raise ValueError("Unexpected title overlap")
    return kept


def path(name):
    return ROOT/f"blend-{name}.json"


def pair(low,high):
    if {k:v for k,v in low.items() if k!="confidence"}!={k:v for k,v in high.items() if k!="confidence"}:
        raise ValueError("Calibration cannot alter decisions")
    a,b = (float(r["confidence"]) for r in (low,high))
    if not 0<=a<=b<=1 or (a!=b and b>=.9):
        raise ValueError("Unexpected forecast range")
    return a,b


def training_rows(results):
    _,low,high = results
    rows = []
    for a,b in zip(low,high,strict=True):
        p,q = pair(a,b)
        if p!=q:
            rows.append((a["document"],a["unanimous"],p,q,a["exact"]))
    return rows


def fit(rows,mode):
    # Brier-optimal convex weight: project the residual on the change
    # between the two frozen forecasts. Unsupported groups stay at zero.
    weights = []
    for unanimous in (False,True):
        samples = [(q-p,y-p) for _,flag,p,q,y in rows if mode!="split" or flag==unanimous]
        mass = sum(d*d for d,_ in samples)
        w = sum(d*r for d,r in samples)/mass if mass else 0.
        weights.append(min(1.,max(0.,w)) if mode!="fallback" else 0.)
    return weights


def probability(weights,p,q,unanimous):
    if p==q:
        return p
    w = weights[int(unanimous)]
    if not 0<=w<=1 or not 0<=p<q<.9:
        raise ValueError("Invalid blend or tier")
    return min(q,max(p,p+w*(q-p)))


def select(results):
    rows = training_rows(results)
    groups = sorted({row[0] for row in rows})
    if len(groups)<5:
        raise ValueError("Insufficient independent development documents")
    folds = {group:i%5 for i,group in enumerate(groups)}
    scores = {}
    for mode in ("fallback","pooled","split"):
        errors = []
        for i in range(5):
            weights = fit([r for r in rows if folds[r[0]]!=i],mode)
            errors.extend((probability(weights,p,q,flag)-y)**2
                          for doc,flag,p,q,y in rows if folds[doc]==i)
        scores[mode] = math.fsum(errors)/len(rows)
    best = min(scores,key=scores.get)
    print("eligible",len(rows),"documents",len(groups),"grouped Brier",scores,"selected",best)
    return fit(rows,best)


def adjusted(results,weights):
    guard,low,high = results
    new = []
    for old,a,b in zip(guard,low,high,strict=True):
        if old["id"]!=a["id"]:
            raise ValueError("Unpaired baseline")
        p,q = pair(a,b)
        new.append(dict(a,confidence=probability(weights,p,q,a["unanimous"])))
    return new


def replay(weights):
    # Reuse pinned final forecasts, not a rerank or a new model pass.
    for name,pin in {
        "paired-pro.jsonl":"e12395afc811b80f08fb86db00429d903a1822d6629e8ef79e87f003266e8be1",
        "paired-std.jsonl":"fc68a01976a4636e187a57d7273aa418961fc51201f166275ff097bceedcc5b1",
        "frozen/qwen3-8b.json":"ed420fc31e042b3f7eee5e6321fd22ab84d27a8bec5afa0f84e1db86653de726"
    }.items():
        if hashlib.sha256((BASE/name).read_bytes()).hexdigest()!=pin:
            raise ValueError("Changed replay agreement inputs")
    files = {"fallback":"0e25b8ea06252df956fb22bb729019db4b5268cc16c1b902315a8de348865076",
             "transfer":"31d6fa15a904b3d645960f8b99667c49bed15e3ef758d9455f711f8fec681e7c"}
    inputs = []
    for name,pin in files.items():
        source = ROOT/f"{name}-pro.csv"
        if hashlib.sha256(source.read_bytes()).hexdigest()!=pin:
            raise ValueError("Changed replay forecasts")
        inputs.append(release933.rows(source))
    drafts = load(BASE/"frozen/qwen3-8b.json")
    out = ROOT/"blend-pro.csv"
    with (BASE/"paired-pro.jsonl").open() as first,(BASE/"paired-std.jsonl").open() as other, \
            out.with_suffix(".tmp").open("w",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=list(inputs[0][0]),lineterminator="\n")
        writer.writeheader()
        for a,b,d,x,y in zip(*inputs,drafts,first,other,strict=True):
            p,q = pair(a,b)
            left,right = json.loads(x),json.loads(y)
            if not a["id"]==d["id"]==left["id"]==right["id"]:
                raise ValueError("Changed replay order")
            draft = norm(d.get("span",""))
            agree = bool(draft and norm(left["reader"]["span"])==norm(right["reader"]["span"])==draft)
            writer.writerow(dict(a,confidence=probability(weights,p,q,agree)))
    out.with_suffix(".tmp").replace(out)
    return release933.compare("pro","933","933",p0=True,review=True,recovery=True,
                              scope=True,document=True,anchor=True,consistency=True,guard=True,
                              focus=True,boundary=True,revision="blend")


def features(cases,drafts):
    trials = (guard933,fallback933,draftgate933)
    results = holdout933.predict(cases,trials,drafts=drafts)
    for rows in results:
        for r in rows:
            if r["answer"]:
                r["answer"] = digest(r["answer"])
    return results


def collect(name):
    if name not in MANIFEST and name not in map(str,range(len(reference933.FROZEN))):
        raise ValueError("Unknown batch")
    if path(name).exists():
        raise FileExistsError(path(name))
    if name in MANIFEST:
        group = splits()[name]
        cases = group["reference"]+group["narrative"]
        if digest(json.dumps(cases,sort_keys=True))!=MANIFEST[name]:
            raise ValueError("Unexpected source manifest")
        drafts = checked(target(name),DRAFTS[name])["drafts"]
        if list(drafts)!=[q["id"] for q,_,_ in cases] or any(drafts[q["id"]] not in t for q,t,_ in cases):
            raise ValueError("Unpaired fresh drafts")
    else:
        cases,drafts = reference933.frozen(int(name))
        group = {"narrative" if name=="5" else "reference":cases}
    data = {domain:features(items,drafts) for domain,items in group.items()}
    with path(name).open("x") as out:
        json.dump(data,out,allow_nan=False)
    print(name,hashlib.sha256(path(name).read_bytes()).hexdigest(),flush=True)


SNAPSHOTS = {
    "0":"494b89ed3e663245fa00322c2a3eb46b30f8448e76b328590b3767644393f7e8",
    "1":"964623e3cc8dba09002a26be497bfff934734d8996f3a219003468bf9de40a3c",
    "2":"5ae20c3dcdd72a13a4cf67b3827364c8262c5214fff3f08b3a174862f58aae52",
    "3":"bb971ca8ee382db52719d8a82f9279608796bc71af5d520340e365c36b807d33",
    "4":"2e4df1361fcf9a435c70ccd928a88df6f6c0bc43a3724ef460ec3620caa259c8",
    "5":"48743202eb1b46ad13aa252e48409e5203d77910937801ffc92dd310e29bf855",
    "development":"f9815bf24734e39e5d26c01a586968dd1efac6fe2369328490fb6bae449e701d",
    "validation":"5bb23e1e65de5f1c09603d5b20ca2a3b016248051cd0c6ae752ec07e9a01f1b9",
}


def snapshots(name):
    data = checked(path(name),SNAPSHOTS[name])
    if name in MANIFEST:
        data["reference"] = exclude_titles(name,data["reference"])
    return data


def profile():
    # No validation data, replay labels or document identifiers in the profile.
    return {domain:select(rows) for domain,rows in snapshots("development").items()}


def check_drafts(weights):
    if weights!={"reference":[0.,0.],"narrative":[0.,0.]}:
        raise ValueError("Changed frozen development fit")
    passed = replay(weights["reference"])
    for name in [*map(str,range(len(reference933.FROZEN))),"validation"]:
        for domain,results in snapshots(name).items():
            candidate = adjusted(results,weights[domain])
            print("batch",name,domain,"vs guard")
            passed &= holdout933.compare((results[0],candidate))
            print("batch",name,domain,"vs fallback")
            passed &= holdout933.compare((results[1],candidate))
    return passed


if __name__=="__main__":
    if sys.argv[1:]==["--fit"]:
        print(profile())
    elif sys.argv[1:] in (["--checkpoint"],["--drafts"]):
        weights = profile()
        print("Development weights",weights)
        passed = check_drafts(weights)
        if "--checkpoint" in sys.argv:
            # Without drafts both endpoints use identical forecasts.
            passed &= reference933.reader_checkpoint((guard933,draftgate933))
        sys.exit(0 if passed else 1)
    else:
        for name in sys.argv[1:]:
            collect(name)
