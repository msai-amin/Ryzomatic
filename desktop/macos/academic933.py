"""Evidence-conditioned P0 experiment. No source text in generated feature caches."""
import csv
import hashlib
import json
from pathlib import Path
import re
import sys
import tarfile

sys.path.insert(0,str(Path(__file__).resolve().parent))
import benchmark927
import review933
from evidence933 import reader_signals
from score928 import Verifier, decide928, load, norm

ROOT = Path(".build/933")
ARCHIVE = ROOT/"qasper-test.tgz"
DIGEST = "72a52a41193e2838b8074f80ac074b94f956b84886c36a61c58a7df4171bdd72"
FROZEN = {
    "std":"f83f3c7fa809de5eb8a87801e2aa6edeb646fbd925bfaf1813b9a883c5ad4fba",
    "pro":"3c6d98c22844857ec8f33347b29be8699d73f485295ab4ad32b2490a93d2e2db",
}


def papers(path,split):
    with tarfile.open(path) as archive:
        return json.load(archive.extractfile(f"qasper-{split}-v0.3.json"))


def paragraph(q,paper):
    # Deterministic lexical retrieval for unanswerable cases, without a gold span.
    def terms(s):
        return set(re.findall(r"\w{4,}",s.casefold()))
    query = terms(q)
    texts = [p[:1800] for section in paper["full_text"] for p in section["paragraphs"] if p.strip()]
    return max(texts,key=lambda t:len(terms(t)&query),default="")


def example(item,paper):
    answers = [a["answer"] for a in item["answers"]]
    if not answers:
        return None
    if all(a["unanswerable"] for a in answers):
        return paragraph(item["question"],paper),[]
    if any(a["unanswerable"] for a in answers):
        return None
    singles = [a for a in answers if len(a["extractive_spans"])==1]
    for a in singles:
        if not a["evidence"] or any(t.startswith("FLOAT SELECTED") for t in a["evidence"]):
            continue
        context = " ".join(a["evidence"])[:1800]
        if a["extractive_spans"][0] in context:
            gold = [b["extractive_spans"][0] for b in singles if b["extractive_spans"][0] in context]
            return context,gold


def academic(test):
    source = Path(".build/921/data/qasper.tgz")
    data = papers(source,"dev")
    questions,docs = set(),set()
    blocked_ids,blocked_titles = set(),set()
    if test:
        if benchmark927.digest(ARCHIVE.read_bytes())!=DIGEST:
            raise ValueError("Unexpected QASPER archive")
        data.update(papers(source,"train"))
        blocked_ids = set(data) | {p.stem for p in Path(".build/927/papers").glob("*.pdf")}
        blocked_titles = {benchmark927.normalized(p["title"]) for p in data.values()}
        questions,docs = benchmark927.development()
        data = papers(ARCHIVE,"test")
    for key,paper in data.items():
        if key in blocked_ids or benchmark927.normalized(paper["title"]) in blocked_titles:
            continue
        for item in paper["qas"]:
            q = item["question"]
            if not q.strip() or len(q)>800 or benchmark927.normalized(q) in questions:
                continue
            case = example(item,paper)
            if not case:
                continue
            text,gold = case
            if not text or benchmark927.digest(benchmark927.normalized(text).encode()) in docs:
                continue
            questions.add(benchmark927.normalized(q))
            yield key,item["question_id"],q,text,gold,"",None,None


def signals(d,primary,peer):
    info = reader_signals(primary,peer,d["answer"])
    return [float(info["peer"]),float(d["generated"]),d["answerability"],
            d["support"],d["opposition"],d["relevance"],*info["competition"]]


def general(ed,split):
    from fit927 import history
    other = "std" if ed=="pro" else "pro"
    held = load("questions926.json")
    if split=="925":
        peers = {r["key"]:r["reader"] for r in history(other)}
        if set(held).intersection(peers):
            raise ValueError("Development overlap")
        for r in history(ed):
            yield r["group"],r["key"],r["q"],r["context"],r["gold"],r["proposal"],r["reader"],peers[r["key"]]
        return
    if split!="926":
        raise ValueError("Unknown split")
    base = Path(".build/926/data")
    model = "llama3.2-1b" if ed=="std" else "qwen3-8b"
    pages = [p for doc in load(base/"dev-v2.0.json")["data"] for p in doc["paragraphs"]]
    drafts = load(base/f"frozen/{model}.json")
    with (base/f"paired-{ed}.jsonl").open() as first,(base/f"paired-{other}.jsonl").open() as second:
        for key,d,l,r in zip(held,drafts,first,second,strict=True):
            a,b = json.loads(l),json.loads(r)
            if not key==a["id"]==b["id"]==d["id"]:
                raise ValueError("Unpaired readers")
            page = pages[d["index"]]
            item = next(q for q in page["qas"] if q["id"]==key)
            yield (d["index"],key,item["question"][:800],page["context"][:1800],
                   [x["text"] for x in item["answers"]],d.get("span",""),a["reader"],b["reader"])


def collect(ed,split):
    ROOT.mkdir(exist_ok=True,parents=True)
    roots = {"std":".build/921","pro":".build/922/proModels"}
    other = "std" if ed=="pro" else "pro"
    v = Verifier(roots[ed],".build/ranker92")
    v.models["secondary"] = Verifier(roots[other]).models["qa"]
    fit = load(f"confidence927-{ed}.json")
    gate = load("verifier928-pro.json" if ed=="pro" else "answerability928-std.json")
    profiles = load(f"span933-{ed}.json")
    science = split in ("dev","test")
    cases = academic(split=="test") if science else general(ed,split)
    target = ROOT/f"evidence-{split}-{ed}.jsonl"
    with target.with_suffix(".tmp").open("w") as out:
        for i,(group,key,q,t,gold,draft,a,b) in enumerate(cases,1):
            d = decide928(v,q,[t],draft,fit,gate,reader=a,second=b,academic=[science],
                          profiles=profiles,strict30=True,trial=review933)
            span = d["answer"]
            features = signals(d,a or v.span(q,t),b or v.secondary(q,t)) if span else []
            exact = bool(span) and norm(span) in {norm(g) for g in gold}
            row = dict(group=group,id=key,missing=int(not gold),p=d["confidence"],
                       y=int(exact),x=features,trace=bool(span and span in t))
            print(json.dumps(row,allow_nan=False),file=out)
            if i%100==0:
                out.flush()
                print(ed,split,i,flush=True)
    target.with_suffix(".tmp").replace(target)


def design(rows):
    import numpy as np
    # Evidence features plus the original forecast. Labels and document
    # identities never enter the prediction vector.
    x = np.array([[r["p"],*r["x"]] for r in rows],dtype=float)
    if x.shape!=(len(rows),11) or not np.isfinite(x).all() or not ((0<=x[:,0])&(x[:,0]<=1)).all():
        raise ValueError("Invalid evidence vector")
    return x


def inputs(rows,model):
    import numpy as np
    x = design(rows)
    features = np.clip((x-model["center"])/model["scale"],-4,4)
    return np.column_stack((np.ones(len(rows)),features))


def fit(rows,penalty):
    import numpy as np
    x = design(rows)
    y = np.array([r["y"] for r in rows],dtype=float)
    model = dict(center=x.mean(axis=0).tolist(),scale=np.maximum(x.std(axis=0),.1).tolist())
    X = inputs(rows,model)
    p = x[:,0]
    lo = np.where(p>=.9,.9,0.)
    width = np.where(p>=.9,.1,.9)
    fraction = np.clip((p-lo)/width,1e-9,1-1e-9)
    base = np.log(fraction/(1-fraction))
    # Fisher scoring for a ridge-regularized log-odds correction. The
    # probability link stays strictly within the original confidence tier.
    w = np.zeros(X.shape[1])
    for _ in range(60):
        z = 1/(1+np.exp(-np.clip(base+X@w,-30,30)))
        mu = lo+width*z
        deriv = width*z*(1-z)
        slope = deriv/np.maximum(mu*(1-mu),1e-12)
        gradient = X.T@(slope*(mu-y))+penalty*w
        fisher = X.T@((slope*deriv)[:,None]*X)+penalty*np.eye(len(w))
        step = np.linalg.solve(fisher,gradient)
        w -= .5*step
        if np.linalg.norm(step)<1e-6:
            break
    return dict(model,weights=w.tolist(),penalty=penalty)


def forecasts(rows,model):
    from reliability933 import adjust
    if model is None:
        return [r["p"] for r in rows]
    shifts = inputs(rows,model)@model["weights"]
    return [adjust(r["p"],[float(d)]*2) for r,d in zip(rows,shifts,strict=True)]


def statistics(rows,probs):
    from reliability933 import metrics
    return metrics([(r["group"],p,r["y"]) for r,p in zip(rows,probs,strict=True)])


def choose(rows):
    groups = sorted({r["group"] for r in rows},key=lambda g:hashlib.sha256(str(g).encode()).digest())
    fold = {g:i%5 for i,g in enumerate(groups)}
    if len(groups)<5:
        raise ValueError("Insufficient distinct documents")
    trials = []
    for penalty in (1,4,16,64,256):
        observed,predicted = [],[]
        for k in range(5):
            train = [r for r in rows if fold[r["group"]]!=k]
            validation = [r for r in rows if fold[r["group"]]==k]
            observed.extend(validation)
            predicted.extend(forecasts(validation,fit(train,penalty)))
        ece,brier = statistics(observed,predicted)
        trials.append((ece+brier,penalty,ece,brier))
    best = min(trials)
    print("development",len(rows),"answers",len(groups),"documents; ECE/Brier before",
          statistics(rows,[r["p"] for r in rows]),"out of fold",best[2:],"penalty",best[1])
    return fit(rows,best[1])


def records(ed,split):
    rows = [json.loads(line) for line in (ROOT/f"evidence-{split}-{ed}.jsonl").read_text().splitlines()]
    expected = {"dev":433,"test":550,"925":3000,"926":3000}
    if len(rows)!=expected[split] or len({r["id"] for r in rows})!=len(rows):
        raise ValueError("Incomplete or duplicate records")
    if any(r["trace"]!=bool(r["x"]) or (r["y"] and (not r["x"] or r["missing"])) for r in rows):
        raise ValueError("Inconsistent extraction")
    if split in ("dev","test"):
        expected_cases = [(group,key,int(not gold)) for group,key,_,_,gold,_,_,_ in academic(split=="test")]
        if [(r["group"],r["id"],r["missing"]) for r in rows]!=expected_cases:
            raise ValueError("Academic manifest mismatch")
    elif [r["id"] for r in rows]!=load(f"questions{split}.json"):
        raise ValueError("General manifest mismatch")
    if split=="926":
        # Frozen proposals index paragraphs, not independent articles.
        titles = [doc["title"] for doc in load(".build/926/data/dev-v2.0.json")["data"]
                  for _ in doc["paragraphs"]]
        for row in rows:
            row["group"] = titles[row["group"]]
    return rows


def train(ed):
    models = {}
    for split in ("dev","925"):
        data = records(ed,split)
        if {r["id"] for r in data}.intersection(load("questions926.json")):
            raise ValueError("Regression leakage")
        models[split] = choose([r for r in data if r["x"]])
    result = ROOT/f"conditioned-{ed}.json"
    result.write_text(json.dumps(models,allow_nan=False,indent=2)+"\n")
    if hashlib.sha256(result.read_bytes()).hexdigest()!=FROZEN[ed]:
        raise ValueError("Training did not reproduce the frozen profile")


def profile(ed):
    path = Path(__file__).with_name(f"conditioned933-{ed}.json")
    if hashlib.sha256(path.read_bytes()).hexdigest()!=FROZEN[ed]:
        raise ValueError("Unexpected calibration profile for "+ed)
    return load(path)


def calibrated_result(decision,primary,peer,models,*,academic):
    """Offline only: preserve the selected span, source and abstention decision."""
    if not academic or not decision["answer"]:
        return decision
    row = dict(p=decision["confidence"],x=signals(decision,primary,peer))
    return dict(decision,confidence=forecasts([row],models["dev"])[0])


def intervals(rows,probs):
    """Resample papers rather than treating nearby questions as independent."""
    import numpy as np
    groups = {key:i for i,key in enumerate(sorted({r["group"] for r in rows}))}
    totals = np.zeros((len(groups),23))
    for r,new in zip(rows,probs,strict=True):
        acc = totals[groups[r["group"]]]
        acc[22] += 1
        for j,p in enumerate((r["p"],new)):
            acc[j*10+min(9,int(10*p))] += p-r["y"]
            acc[20+j] += (p-r["y"])**2
    weights = np.random.default_rng(933).multinomial(len(groups),[1/len(groups)]*len(groups),size=2000)
    totals = weights@totals
    ece = (abs(totals[:,10:20]).sum(axis=1)-abs(totals[:,:10]).sum(axis=1))/totals[:,22]
    brier = (totals[:,21]-totals[:,20])/totals[:,22]
    return np.quantile([ece,brier],[.025,.975],axis=1).T.tolist()


def assess(data,model):
    answered = [r for r in data if r["x"]]
    old = [r["p"] for r in answered]
    new = forecasts(answered,model)
    if any((a>=.9)!=(b>=.9) or not 0<=b<=1 for a,b in zip(old,new,strict=True)):
        raise ValueError("Tier changed")
    before,after = statistics(answered,old),statistics(answered,new)
    high = [r for r in answered if r["p"]>=.9]
    summary = dict(documents=len({r["group"] for r in data}),questions=len(data),
                   answerable=sum(not r["missing"] for r in data),
                   attempts=sum(not r["missing"] for r in answered),
                   exact=sum(r["y"] for r in answered),
                   false_accepts=sum(r["missing"] for r in answered),
                   high_correct=sum(r["y"] for r in high),high_total=len(high),
                   before=before,after=after,delta95=intervals(answered,new))
    print(json.dumps(summary))
    return summary,dict(zip((r["id"] for r in answered),new,strict=True))


def evaluate(ed):
    from release933 import compare,decision_digest,TRIAL_DECISIONS
    models = profile(ed)
    held = records(ed,"test")
    dev = records(ed,"dev")
    for field in ("group","id"):
        if {r[field] for r in dev}.intersection(r[field] for r in held):
            raise ValueError("Academic split overlap")
    print(ed,"independent QASPER evidence")
    report,_ = assess(held,models["dev"])
    valid = all(b<=a for a,b in zip(report["before"],report["after"]))
    print(ed,"rejected general profile diagnostic")
    trial = records(ed,"926")
    assess(trial,models["925"])
    print(ed,"paired trial with academic-only adjustment")
    _,probs = assess(trial,None)
    with (ROOT/f"review-{ed}.csv").open() as f:
        saved = list(csv.DictReader(f))
    if decision_digest(saved)!=TRIAL_DECISIONS[ed]:
        raise ValueError("Changed trial")
    for row,record in zip(saved,trial,strict=True):
        if (row["id"]!=record["id"] or int(row["exact"])!=record["y"] or
                int(row["refused"])!=int(not record["x"]) or float(row["confidence"])!=record["p"]):
            raise ValueError("Trial not reproduced: "+row["id"])
        if record["x"]:
            row["confidence"] = probs[record["id"]]
    if decision_digest(saved)!=TRIAL_DECISIONS[ed]:
        raise ValueError("Changed decisions")
    with (ROOT/f"conditioned-{ed}.csv").open("w",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=saved[0],lineterminator="\n")
        writer.writeheader()
        writer.writerows(saved)
    passed = compare(ed,"933","933",p0=True,review=True,conditioned=True)
    print("Independent calibration retention:","PASS" if valid else "FAIL")
    return valid and passed


if __name__=="__main__":
    if len(sys.argv)!=3 or sys.argv[1] not in FROZEN or sys.argv[2] not in (
            "dev","925","fit","926","test","evaluate"):
        sys.exit("academic933.py {std,pro} {dev,925,fit,926,test,evaluate}")
    if sys.argv[2]=="fit":
        train(sys.argv[1])
    elif sys.argv[2]=="evaluate":
        sys.exit(0 if evaluate(sys.argv[1]) else 1)
    else:
        collect(*sys.argv[1:])
