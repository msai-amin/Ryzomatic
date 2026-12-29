"""Fit monotone and temperature calibrators without reading the frozen set."""
import math,json,sys,tarfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import numpy as np
from verify import Verifier
from arbitrate import options,choose,words
from re import sub

def isotonic(rows):
    groups = []
    for x,y in sorted(rows):
        groups.append([x,y,1])
        while len(groups)>1:
            a,b = groups[-2:]
            if a[0]!=b[0] and a[1]/a[2] < b[1]/b[2]:
                break
            groups[-2:] = [[b[0],a[1]+b[1],a[2]+b[2]]]
    return [[x, y/n] for x,y,n in groups]

def apply(model,x):
    if isinstance(model,list):
        return next((p for top,p in model if x<=top),model[-1][1])
    x = min(.99999,max(.00001,x))
    return 1/(1+((1-x)/x)**(1/model))

def fit(rows,key):
    def loss(m,data):
        return sum((apply(m,x)-y)**2 for x,y in data)/len(data)
    train,test = rows[1::2]+rows[2::4],rows[::4]
    # Interleave pairs before splitting to avoid all positives in one fold.
    rng=np.random.default_rng(923)
    rng.shuffle(rows)
    train,test=rows[len(rows)//4:],rows[:len(rows)//4]
    temps=[.5,.75,1.,1.25,1.5,2.,3.]
    temp=min(temps,key=lambda t:loss(t,train))
    iso=isotonic(train)
    print(key,len(rows),"Brier temperature/isotonic",loss(temp,test),loss(iso,test),flush=True)
    return isotonic(rows) if loss(iso,test)<loss(temp,test) else min(temps,key=lambda t:loss(t,rows))

def norm(s):
    return " ".join(w for w in sub(r"[^\w\s]","",s.lower()).split() if w not in {"a","an","the"})

if __name__=="__main__":
    ed=sys.argv[1]
    v=Verifier(".build/922/proModels" if ed=="pro" else ".build/921")
    old=Path(".build/922/data")
    policy=json.loads(Path("policy-"+ed+".json").read_text())
    data=json.loads((old/"dev-v2.0.json").read_text())
    pages=[p for a in data["data"] for p in a["paragraphs"]]
    questions={q["id"]:q for p in pages for q in p["qas"]}
    pairs={k:[] for k in ("accuracy","answerable","relevance")}
    for row in json.loads((old/"final"/("qwen3-8b.json" if ed=="pro" else "llama3.2-1b.json")).read_text()):
        q=questions[row["id"]]
        text=pages[row["index"]]["context"][:1800]
        query=q["question"]
        opts=options(v,query,[text],row.get("span",""))
        if not opts: continue
        choose(opts,policy)
        gold={norm(a["text"]) for a in q["answers"]}
        for c in opts:
            pairs["accuracy"].append((c["confidence"],int(norm(c["span"]) in gold)))
        pairs["answerable"].append((1/(1+math.exp(-max(-50,opts[0]["margin"])/3)),int(bool(gold))))
        terms=words(query)
        for context,y in [(text,1),(pages[row["index"]-1]["context"],0)]:
            pairs["relevance"].append((len(terms&words(context))/max(1,len(terms)),y))
    if ed=="std":
        with tarfile.open(".build/921/data/scifact.tgz") as f:
            docs={str(d["doc_id"]):d["abstract"] for d in map(json.loads,f.extractfile("data/corpus.jsonl"))}
            claims=[c for c in map(json.loads,f.extractfile("data/claims_train.jsonl")) if c["evidence"]]
        for i,c in enumerate(claims):
            key,annotations=next(iter(c["evidence"].items()))
            a=annotations[0]
            proof=" ".join(docs[key][j] for j in a["sentences"])
            for claim,label in [(c["claim"],a["label"]),(claims[i-1]["claim"],"NEUTRAL")]:
                s=v.nli(proof,claim)
                for name,target in [("entailment","SUPPORT"),("contradiction","CONTRADICT")]:
                    pairs.setdefault(name,[]).append((s[name],int(label==target)))
    Path("calibration-"+ed+".json").write_text(json.dumps({k:fit(r,k) for k,r in pairs.items()},indent=2)+"\n")
