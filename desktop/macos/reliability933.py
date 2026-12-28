"""Fit on 924, validate on 923, then replay without fitting on 926."""
import json
import math
import csv
from statistics import mean, median
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))


def collect(ed):
    import review933
    from score928 import Verifier, decide928, load, norm
    roots = {"std":".build/921","pro":".build/922/proModels"}
    model = "llama3.2-1b" if ed=="std" else "qwen3-8b"
    v = Verifier(roots[ed],".build/ranker92")
    v.models["secondary"] = Verifier(roots["pro" if ed=="std" else "std"]).models["qa"]
    fit = load(f"confidence927-{ed}.json")
    gate = load("verifier928-pro.json" if ed=="pro" else "answerability928-std.json")
    profiles = load(f"span933-{ed}.json")
    seen = set(load("questions926.json")) | set(load("questions925.json"))
    for batch,size in [(924,2000),(923,1000)]:
        base = Path(f".build/{batch}/data")
        pages = [(doc["title"],page) for doc in load(base/"dev-v2.0.json")["data"]
                 for page in doc["paragraphs"]]
        drafts = load(base/f"frozen/{model}.json")
        ids = {r["id"] for r in drafts}
        if len(ids)!=size or len(drafts)!=size or seen & ids:
            raise ValueError("Incomplete or overlapping development split")
        seen.update(ids)
        path = Path(f".build/933/reliability-{batch}-{ed}.jsonl")
        path.parent.mkdir(parents=True,exist_ok=True)
        with path.with_suffix(".tmp").open("w") as out:
            for i,r in enumerate(drafts,1):
                title,page = pages[r["index"]]
                item = next(q for q in page["qas"] if q["id"]==r["id"])
                d = decide928(v,item["question"][:800],[page["context"][:1800]],
                              r.get("span",""),fit,gate,profiles=profiles,strict30=True,trial=review933)
                exact = bool(d["answer"]) and norm(d["answer"]) in {norm(a["text"]) for a in item["answers"]}
                print(json.dumps([title,d["confidence"],int(exact),bool(d["answer"])]),file=out)
                if i%250==0:
                    out.flush()
                    print(ed,batch,i,flush=True)
        path.with_suffix(".tmp").replace(path)


def samples(ed,batches):
    rows = []
    for batch in batches:
        size = {924:2000,923:1000}[batch]
        path = Path(f".build/933/reliability-{batch}-{ed}.jsonl")
        records = [json.loads(line) for line in path.read_text().splitlines()]
        if len(records)!=size:
            raise ValueError("Incomplete forecasts")
        for article,p,y,answered in records:
            if not 0<=p<=1 or y not in (0,1) or (not answered and y):
                raise ValueError("Invalid forecast")
            if answered:
                rows.append((article,p,y))
    return rows


def diagnostics(rows):
    for high in (False,True):
        tier = [(a,p,y) for a,p,y in rows if (p>=.9)==high]
        articles = {a for a,p,y in tier}
        means = [mean(y-p for a,p,y in tier if a==name) for name in articles]
        print("high" if high else "low",len(tier),"mean, macro, median residual",
              mean(y-p for _,p,y in tier),mean(means),median(means))


def offsets(rows):
    from evidence933 import tier_probability
    # Pool in each confidence tier. A unit normal prior on the log odds
    # shift limits sensitivity to small samples and saturated probabilities.
    result = []
    for high in (False,True):
        tier = [(p,y) for _,p,y in rows if (p>=.9)==high]
        if not tier:
            raise ValueError("Missing confidence tier")
        def loss(delta):
            score = .5*delta*delta
            for p,y in tier:
                q = tier_probability(p,delta)
                score -= math.log(max(1e-12,q if y else 1-q))
            return score
        lo,hi = -4.,4.
        for _ in range(48):
            left,right = (2*lo+hi)/3,(lo+2*hi)/3
            if loss(left)<loss(right):
                hi = right
            else:
                lo = left
        result.append((lo+hi)/2)
    return result


def adjust(p,fit):
    from evidence933 import tier_probability
    if not 0<=p<=1:
        raise ValueError("Invalid probability")
    if p==0 or p==1:
        return p
    value = tier_probability(p,fit[int(p>=.9)])
    return max(.9,value) if p>=.9 else min(math.nextafter(.9,0.),value)


def metrics(rows,fit=None):
    bins = [0.]*10
    squared = 0.
    for _,p,y in rows:
        if fit:
            p = adjust(p,fit)
        residual = p-y
        bins[min(9,int(p*10))] += residual
        squared += residual**2
    return sum(map(abs,bins))/len(rows),squared/len(rows)


def evaluate(ed):
    fit = offsets(samples(ed,[924]))
    validation = samples(ed,[923])
    before,after = metrics(validation),metrics(validation,fit)
    valid = all(b<=a for a,b in zip(before,after))
    print(ed,"offsets",fit,"validation ECE, Brier",before,"->",after,"PASS" if valid else "FAIL")
    root = Path(".build/933")
    with (root/f"review-{ed}.csv").open() as source:
        records = list(csv.DictReader(source))
    from release933 import decision_digest, TRIAL_DECISIONS
    if decision_digest(records)!=TRIAL_DECISIONS[ed]:
        raise ValueError("Trial decision mismatch")
    for r in records:
        if r["refused"]=="0":
            r["confidence"] = adjust(float(r["confidence"]),fit)
    if decision_digest(records)!=TRIAL_DECISIONS[ed]:
        raise ValueError("Calibration changed trial outcomes")
    with (root/f"reliability-{ed}.csv").open("w",newline="") as out:
        writer = csv.DictWriter(out,fieldnames=records[0],lineterminator="\n")
        writer.writeheader()
        writer.writerows(records)
    return valid


if __name__=="__main__":
    if "--report" in sys.argv:
        diagnostics(samples(sys.argv[1],[924,923]))
        ed = sys.argv[1]
        valid = evaluate(ed)
        from release933 import compare
        passed = compare(ed,"933","933",p0=True,review=True,calibrated=True)
        sys.exit(0 if valid and passed else 1)
    else:
        collect(sys.argv[1])
