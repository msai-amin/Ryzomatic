"""Fit on 0.9.2.1 data only. Score --final after freezing the policy."""
import json, re, sys
from pathlib import Path
import numpy as np
here = Path(__file__).resolve().parent
sys.path.insert(0,str(here))
from verify import Verifier
from arbitrate import options, choose

edition, mode = sys.argv[1:]
base = Path(".build/922")
old = Path(".build/921/data")
pro = edition == "pro"
v = Verifier(base/"proModels" if pro else old.parent)
model = "qwen3-8b.json" if pro else "llama3.2-1b.json"
pages = [p for a in json.loads((old/"dev-v2.0.json").read_text())["data"] for p in a["paragraphs"]]
questions = {q["id"]:q for p in pages for q in p["qas"]}
policyFile = here/("policy-"+edition+".json")

def norm(s):
    return " ".join(w for w in re.sub(r"[^\w\s]", "", s.lower()).split() if w not in {"a","an","the"})

def data(path):
    for row in json.loads((path/model).read_text()):
        q = questions[row["id"]]
        source = pages[row["index"]]["context"][:1800]
        candidates = options(v,q["question"][:800],[source],row.get("span",""))
        yield q,{norm(a["text"]) for a in q["answers"]},source,candidates

if mode=="fit":
    features, labels = [], []
    for split in ("calibration","holdout"):
        for q,gold,_,candidates in data(old/split):
            for c in candidates:
                features.append(c["features"])
                labels.append(int(norm(c["span"]) in gold))
    x,y = np.array(features),np.array(labels)
    w = np.zeros(x.shape[1])
    for _ in range(25):
        p = 1/(1+np.exp(-x@w))
        h = x.T @ (x*(p*(1-p))[:,None]) + np.eye(len(w))
        w -= np.linalg.solve(h,x.T@(p-y)+w)
    policy = dict(weights=w.round(7).tolist(),cutoff=.55)
    print(edition,policy,flush=True)
    policyFile.write_text(json.dumps(policy,indent=2)+"\n")
elif mode=="score":
    policy = json.loads(policyFile.read_text())
    results = []
    for q,gold,text,candidates in data(base/"data/final"):
        d = choose(candidates,policy)
        a = d["answer"]
        results.append(dict(id=q["id"],missing=q["is_impossible"],refused=not a,
                            exact=bool(a) and norm(a) in gold,trace=bool(a) and a in text,
                            confidence=d["confidence"],reason=d["reason"]))
    assert len(results)==500
    (base/(edition+".json")).write_text(json.dumps(results,indent=2))
    print(edition,sum(r["exact"] for r in results),sum(r["missing"] and r["refused"] for r in results))
else:
    raise ValueError(mode)
