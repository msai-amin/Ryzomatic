"""Learn candidate and answerability scores only from 925, with grouped validation."""
import csv, json, math, statistics, sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import numpy as np
from precision926 import candidates, ranked, calibrated, preflight
from fit923 import norm

def load(p): return json.loads(Path(p).read_text())

def logistic(data,penalty=2):
    x=np.array([a for a,_ in data],dtype=float)
    y=np.array([b for _,b in data],dtype=float)
    w=np.zeros(x.shape[1])
    ridge=np.eye(len(w))*penalty
    ridge[0,0]=.1
    for _ in range(25):
        p=1/(1+np.exp(-np.clip(x@w,-35,35)))
        step=np.linalg.solve(x.T@(x*(p*(1-p))[:,None])+ridge,x.T@(p-y)+ridge@w)
        w-=step
        if np.linalg.norm(step)<1e-6: break
    return w.tolist()

def targets(rows,gold):
    for row in rows:
        value=norm(row["span"])
        yield row,int(bool(value) and value in gold)

def fitreader(ed):
    root=Path(".build/925/data")
    docs=load(root/"dev-v2.0.json")["data"]
    pages=[(i,p) for i,doc in enumerate(docs) for p in doc["paragraphs"]]
    readers=[json.loads(line) for line in Path(f".build/926/dev-{ed}.jsonl").read_text().splitlines()]
    assert len(readers)==3000
    final=set(load("questions926.json"))
    sources={name:load(root/f"frozen/{name}.json") for name in ("llama3.2-1b","qwen3-8b")}
    own="llama3.2-1b" if ed=="std" else "qwen3-8b"
    splits=[[],[],[]]
    for i,r in enumerate(readers):
        base=sources[own][i]
        assert base["id"]==r["id"] and r["id"] not in final
        doc,p=pages[base["index"]]
        q=next(q for q in p["qas"] if q["id"]==r["id"])
        gold={norm(a["text"]) for a in q["answers"]}
        split=2 if doc%4==0 else 1 if doc%4==1 else 0
        splits[split].append((i,q["question"][:800],p["context"][:1800],gold,r["prediction"]))
    train,cal,test=splits
    print("Grouped train/cal/test",*[len(s) for s in splits])
    rank,answerable=[],[]
    for i,q,t,gold,reader in train:
        for row,y in targets(candidates(q,t,sources[own][i].get("span",""),reader),gold):
            rank.append((row["features"],y))
            answerable.append((row["features"],int(bool(gold))))
    fit=dict(rank=logistic(rank),answerable=logistic(answerable))

    def chosen(group,name):
        for i,q,t,gold,reader in group:
            item=sources[name][i]
            assert item["id"]==readers[i]["id"]
            if preflight(q,t): continue
            row=max(ranked(q,t,item.get("span",""),reader,fit),key=lambda r:r["score"],default=None)
            if row and row["score"]>0:
                yield row,int(norm(row["span"]) in gold),bool(gold)
    selected=list(chosen(cal,own))
    fit["scale"]=logistic([([1,math.log(row["score"]/(1-row["score"])),row["generated"],row["answerability"]],y)
                             for row,y,_ in selected],penalty=1)
    # Penalize bad overrides on impossible prompts more than an unanswered item.
    def utility(c):
        return sum((1 if y else -.35 if possible else -2) for row,y,possible in selected if row["score"]>=c)
    cutoff=max((i/100 for i in range(18,65)),key=utility)
    fit["cutoff"]=cutoff
    with open(f"trials926-{ed}.csv","w",newline="") as f:
        out=csv.writer(f,lineterminator="\n")
        out.writerow("reader generator answerable exact missing refused reader_seconds generator_seconds peak_reader_bytes".split())
        for name,records in sources.items():
            picked=[(r,y,a) for r,y,a in chosen(test,name) if r["score"]>=cutoff]
            missing=sum(not gold for _,_,_,gold,_ in test)
            result=[ed,name,len(test)-missing,sum(y for r,y,a in picked),missing,missing-sum(not a for r,y,a in picked),
                    round(statistics.median(readers[i]["elapsed"] for i,*_ in test),4),
                    round(statistics.median(records[i]["duration"] for i,*_ in test),4),readers[-1]["peak"]]
            out.writerow(result)
            print(result)
            if name==own:
                estimates=[(calibrated(r,fit),y) for r,y,a in picked]
    assert len(test)>=500
    fit["validation"]=[]
    for i in range(10):
        binrows=[(p,y) for p,y in estimates if min(9,int(10*p))==i]
        if binrows:
            fit["validation"].append([statistics.mean(x) for x in zip(*binrows)]+[len(binrows)])
    fit["splits"]=list(map(len,splits))
    print("Cutoff",cutoff)
    Path(f"confidence926-{ed}.json").write_text(json.dumps(fit,indent=2)+"\n")

if __name__=="__main__": fitreader(sys.argv[1])
