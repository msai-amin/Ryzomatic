"""General Pro calibration experiment. No changes to desktop defaults."""
import hashlib
import json
from pathlib import Path
import sys

sys.path.insert(0,str(Path(__file__).resolve().parent))
import academic933 as academic
import candidate933
import document933
import disjoint933 as data
from score928 import Verifier,decide928,load,norm

ROOT = Path(".build/933")
FROZEN = Path(__file__).with_name("transfer933-pro.json")
FEATURES = {
    "long":"77c6dcdd74778d823319879d7271c5980100770f54c545083ca7d5f90c126b2c",
    "train":"d52216a866a2ce0a5c1adc4d738f468c286ac3eaa7bafd6609906cf04b56805b",
    "dev":"87af51bd414cc30c8d6583ca8e63a5440892939f5a539f8602578eb86f9dc756",
    "test":"49481edd4efd705cdff4e18acea9772a866d94955d47b9976b99d9dc26e5036a",
}
HASHES = dict(test=data.SHA,train="8a22500def833cf33a4eaaf7c00b5fc144b5fe26d40e6d94a96bd23a88056193",
              dev="6d49a1ace1cebe7c73063551e91548725c75db505e1ada58af81c0e1dd21fe60")


def corpus(split):
    raw = (ROOT/f"duorc-{split}.json").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=HASHES[split]:
        raise ValueError("Changed corpus")
    return json.loads(raw)


def cases(split):
    if split=="test":
        return data.sample()
    titles,questions,docs = data.exclusions()
    ids,plots,items = set(),set(),set()
    # Exclude whole source documents even if no question was selected from them.
    for earlier in ("test",) if split=="train" else ("test","train"):
        for d in corpus(earlier):
            titles.add(data.key(d["title"]))
            ids.add(d["id"])
            plots.add(data.key(d["plot"]))
            for q in d["qa"]:
                items.add(q["id"])
                questions.add(data.key(q["question"]))
    if split in ("long","reserved","unused"):
        pool = corpus("dev")
        for d in pool:
            if len(d["plot"])<=1800:
                ids.add(d["id"])
                titles.add(data.key(d["title"]))
                plots.add(data.key(d["plot"]))
                questions.update(data.key(q["question"]) for q in d["qa"])
                items.update(q["id"] for q in d["qa"])
        # Fixed leading window, chosen before looking at any answers.
        # Keep the last complete sentence and require literal evidence inside it
        # or earlier. A negative annotation applies to the entire source.
        available = []
        limit = {"long":220,"reserved":340}.get(split)
        for d in sorted(pool,key=lambda d:hashlib.sha256(d["id"].encode()).digest()):
            if d["id"] in ids or data.key(d["plot"]) in plots:
                continue
            end = d["plot"].rfind(". ",0,1800)
            if end>=1200:
                available.append(dict(d,plot=d["plot"][:end+1]))
            if len(available)==limit:
                break
        if split in ("reserved","unused"):
            # Exclude the entire first long-document pool, not only its
            # selected questions. Preserve the original split unchanged.
            if len(available)<340:
                raise ValueError("Incomplete reserved document pool")
            start = 340 if split=="unused" else 220
            prior = available[:start]
            titles.update(data.key(d["title"]) for d in prior)
            questions.update(data.key(q["question"]) for d in prior for q in d["qa"])
            items.update(q["id"] for d in prior for q in d["qa"])
            windows = {data.key(d["plot"]) for d in prior}
            available = [d for d in available[start:] if data.key(d["plot"]) not in windows]
    else:
        available = [d for d in corpus(split) if d["id"] not in ids and data.key(d["plot"]) not in plots]
    return [row for row in data.select(available,titles,questions,docs) if row[0]["id"] not in items]


def collect(split):
    source = cases(split)
    print(split,len(source),len({title for _,_,title in source}),flush=True)
    v = Verifier(".build/922/proModels",".build/ranker92")
    v.models["secondary"] = Verifier(".build/921").models["qa"]
    fit,gate,profiles = map(load,["confidence927-pro.json","verifier928-pro.json","span933-pro.json"])
    path = ROOT/f"transfer-{split}.jsonl"
    with path.with_suffix(".tmp").open("w") as out:
        for i,(q,text,title) in enumerate(source,1):
            query = q["question"]
            a,b = v.span(query,text),v.secondary(query,text)
            gold = {norm(r["text"]) for r in q["answers"]}
            row = dict(id=q["id"],group=hashlib.sha256(title.encode()).hexdigest(),missing=not gold)
            for trial in ([document933] if split=="train" else [candidate933,document933]):
                d = decide928(v,query,[text],"",fit,gate,reader=a,second=b,profiles=profiles,
                              strict30=True,trial=trial,source_title=title)
                answer = d["answer"]
                if answer and answer not in text:
                    raise ValueError("Untraced answer")
                row[trial.__name__] = dict(p=d["confidence"],y=int(bool(answer) and norm(answer) in gold),
                                           x=academic.signals(d,a,b) if answer else [])
            print(json.dumps(row,allow_nan=False),file=out)
            if i%100==0:
                print(split,i,flush=True)
    path.with_suffix(".tmp").replace(path)


def records(split):
    raw = (ROOT/f"transfer-{split}.jsonl").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=FEATURES[split]:
        raise ValueError("Changed feature cache")
    rows = [json.loads(line) for line in raw.splitlines()]
    seen = set()
    for row,(q,_,title) in zip(rows,cases(split),strict=True):
        if (row["id"]!=q["id"] or row["id"] in seen or row["missing"]!=bool(not q["answers"])
                or row["group"]!=hashlib.sha256(title.encode()).hexdigest()):
            raise ValueError("Unpaired calibration data")
        seen.add(row["id"])
        for trial in ["document933"] if split=="train" else ["candidate933","document933"]:
            forecast = row[trial]
            if (not 0<=forecast["p"]<=1 or forecast["y"] not in (0,1)
                    or (forecast["y"] and row["missing"])
                    or (not forecast["x"] and (forecast["y"] or forecast["p"]))):
                raise ValueError("Invalid calibration data")
    return rows


def extract(rows,name):
    return [dict(id=r["id"],missing=r["missing"],group=r["group"],**r[name]) for r in rows]


def estimate(rows,bands):
    # Empirical reliability by confidence band and reader agreement.
    # Back off sparse groups toward their tier mean, not the original score.
    from collections import defaultdict
    totals = defaultdict(lambda:[0,0])
    for row in rows:
        for name in buckets(row,bands):
            totals[name][0]+=row["y"]
            totals[name][1]+=1
    return dict(bands=bands,totals=dict(totals))


def buckets(row,bands):
    tier = "high" if row["p"]>=.9 else "low"
    yield tier
    if bands:
        key = tier+":"+str(int(row["p"]*bands))
        yield key
        yield key+":"+str(int(row["x"][0]))


def empirical(row,model):
    rate = .5
    for level,key in enumerate(buckets(row,model["bands"])):
        hits,n = model["totals"].get(key,(0,0))
        prior = 8 if level else 2
        rate = (hits+prior*rate)/(n+prior)
    return max(.9,rate) if row["p"]>=.9 else min(.8999999999999999,rate)


def select_model(rows):
    groups = sorted({r["group"] for r in rows},key=lambda g:hashlib.sha256(g.encode()).digest())
    fold = {g:i%5 for i,g in enumerate(groups)}
    choices = []
    for bands in (0,2,5,10):
        observed,predicted = [],[]
        for k in range(5):
            fit = estimate([r for r in rows if fold[r["group"]]!=k],bands)
            batch = [r for r in rows if fold[r["group"]]==k]
            observed.extend(batch)
            predicted.extend(empirical(r,fit) for r in batch)
        ece,brier = academic.statistics(observed,predicted)
        choices.append((brier,ece,bands))
    print("grouped validation Brier, ECE, bands",choices)
    return estimate(rows,min(choices)[2])


def centered(rows):
    # The reader-only pipeline has no generator. Use its empty indicator
    # slot for the original forecast and estimate absolute probabilities
    # from tier midpoints instead of correcting saturated log odds.
    result = []
    for row in rows:
        if len(row["x"])!=10 or row["x"][1]:
            raise ValueError("Expected reader-only evidence")
        x = list(row["x"])
        x[1] = row["p"]
        result.append(dict(row,p=.95 if row["p"]>=.9 else .45,x=x))
    return result


def train():
    rows = extract(records("train"),"document933")
    answered = [r for r in rows if r["x"]]
    model = dict(direct=academic.choose(centered(answered)),bands=select_model(answered))
    return dict(domain="narrative",mode="reader-only",edition="pro",train=HASHES["train"],model=model)


def calibrate(profile,rows,*,domain,draft=False):
    # Explicit collection type, never a file path, source id or gold annotation.
    if domain!="narrative" or draft or not any(r["x"] for r in rows):
        return [r["p"] for r in rows]
    if (profile["train"]!=HASHES["train"] or profile["domain"]!=domain
            or profile["mode"]!="reader-only" or profile["edition"]!="pro"):
        raise ValueError("Unexpected profile")
    adjusted = iter(academic.forecasts(centered([r for r in rows if r["x"]]),profile["model"]["direct"]))
    # Equal weight: no blending parameter estimated on evaluation labels.
    probabilities = [(next(adjusted)+empirical(r,profile["model"]["bands"]))/2
                     if r["x"] else r["p"] for r in rows]
    for p,r in zip(probabilities,rows,strict=True):
        if not 0<=p<=1 or (p>=.9)!=(r["p"]>=.9):
            raise ValueError("Invalid confidence or changed tier")
    return probabilities


def calibrated_result(decision,primary,peer,profile,*,domain,draft,edition):
    """Offline only, after document933 finishes selection and refusal."""
    if edition!="pro" or domain!="narrative" or draft or not decision["answer"]:
        return decision
    row = dict(p=decision["confidence"],x=academic.signals(decision,primary,peer))
    p, = calibrate(profile,[row],domain=domain,draft=draft)
    return dict(decision,confidence=p)


def retention(baseline,current):
    def ids(rows,predicate):
        return {r["id"] for r in rows if predicate(r)}
    if [r["id"] for r in baseline]!=[r["id"] for r in current]:
        raise ValueError("Unpaired results")
    for test in (lambda r:r["y"],lambda r:r["x"] and not r["missing"],
                 lambda r:not r["x"] and r["missing"],lambda r:r["y"] and r["p"]>=.9):
        if ids(baseline,test)-ids(current,test):
            return False
    high = [[r for r in data if r["p"]>=.9] for data in (baseline,current)]
    hits = [sum(r["y"] for r in h) for h in high]
    return bool(all(high)) and hits[1]*len(high[0])>=hits[0]*len(high[1])


def metrics(rows):
    answers = [r for r in rows if r["x"]]
    if not answers:
        raise ValueError("No answered questions")
    return academic.statistics(answers,[r["p"] for r in answers])


def evaluate(split,profile):
    if split not in ("test","dev","long"):
        raise ValueError("Training data is not a holdout")
    rows = records(split)
    current = extract(rows,"document933")
    probs = calibrate(profile,current,domain="narrative")
    updated = [dict(r,p=p) for r,p in zip(current,probs,strict=True)]
    answered = [r for r in updated if r["x"]]
    high = [r for r in answered if r["p"]>=.9]
    print(split,len({r["group"] for r in rows}),"documents",len(rows),"cases",
          len(answered),"returned",sum(r["y"] for r in answered),"exact",
          sum(r["missing"] for r in answered),"false accepts",
          sum(r["y"] for r in high),"/",len(high),"high")
    passed = True
    for name in ("candidate933","document933"):
        old = extract(rows,name)
        paired = [(a,b) for a,b in zip(old,updated,strict=True) if a["x"] and b["x"]]
        before,after = zip(*paired)
        print(name,"before",metrics(old),"after",metrics(updated),
              "shared delta95",academic.intervals(before,[r["p"] for r in after]))
        passed &= retention(old,updated)
        for a,b in ((old,updated),(before,after)):
            passed &= all(y<=x for x,y in zip(metrics(a),metrics(b),strict=True))
    print(split,"PASS" if passed else "FAIL")
    return passed


if __name__=="__main__":
    step = sys.argv[1]
    if step=="fit":
        profile = train()
        (ROOT/"transfer-profile.json").write_text(json.dumps(profile,allow_nan=False,indent=2))
    elif step=="evaluate":
        profile = load(ROOT/"transfer-profile.json")
        if profile!=load(FROZEN) or profile!=train():
            raise ValueError("Profile does not reproduce from training documents")
        sys.exit(0 if all([evaluate(split,profile) for split in ("test","dev","long")]) else 1)
    else:
        if step not in HASHES and step!="long":
            sys.exit("Expected train, dev, test, fit or evaluate")
        collect(step)
