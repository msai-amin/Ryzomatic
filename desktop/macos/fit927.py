"""Offline development only. Never use 926 regression labels to select thresholds."""
import json,math,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit923 import norm,isotonic
from fit926 import logistic
from precision924 import calibrated
from precision927 import preflight, features, domain, boundary
from precision926 import predict

def load(path): return json.loads(Path(path).read_text())

def history(ed,model=None):
    docs=load(".build/925/data/dev-v2.0.json")["data"]
    pages=[(i,p) for i,d in enumerate(docs) for p in d["paragraphs"]]
    name=model or ("llama3.2-1b" if ed=="std" else "qwen3-8b")
    base=Path(".build/925/data/frozen") if name in ("llama3.2-1b","qwen3-8b") else Path(".build/927/data/frozen")
    proposals={r["id"]:r for r in load(base/(name+".json"))}
    ids=load("questions925.json")
    with open(f".build/926/dev-{ed}.jsonl") as f:
        for key,line in zip(ids,f,strict=True):
            row=json.loads(line)
            if key!=row["id"]: raise ValueError("Mismatched reader ID")
            if key not in proposals: continue
            r=proposals[key]
            article,p=pages[r["index"]]
            q=next(q for q in p["qas"] if q["id"]==key)
            yield dict(q=q["question"][:800],context=p["context"][:1800],reader=row["prediction"],
                proposal=r.get("span",""),gold=[a["text"] for a in q["answers"]],group=article,
                key=key,seconds=r["duration"],elapsed=row["elapsed"],peak=row["peak"])

def calibration(rows):
    # Compare families on a disjoint portion before refitting the selected family.
    def variants(data):
        x=[([math.log(max(1e-5,p)),-math.log(max(1e-5,1-p)),1],y) for p,y in data]
        a,b,c=logistic(x,1)
        return [{"curve":t} for t in (.7,1.,1.3,1.7,2.)]+[
            {"curve":isotonic(data)},{"beta":[max(0,a),max(0,b),c]}]
    if len(rows)<30: return {"curve":1.},[]
    train,test=[r for i,r in enumerate(rows) if i%3],rows[::3]
    loss=[sum((calibrated(p,m)-y)**2 for p,y in test)/len(test) for m in variants(train)]
    chosen=min(range(len(loss)),key=loss.__getitem__)
    return variants(rows)[chosen],loss

def train(ed):
    data=list(history(ed))
    research=[json.loads(s) for s in Path(f".build/927/scholar-{ed}.jsonl").read_text().splitlines()]
    result={"edition":ed}
    validation=[]
    for key in ("general","numeric","science"):
        source=research if key=="science" else data
        train,cal,test=[],[],[]
        for r in source:
            q,t,g,reader=r["q"],r["context"],r.get("proposal",""),r["reader"]
            if preflight(q,t): continue
            x=features(q,t,g,reader)
            if not x: continue
            k=domain(q,key=="science")
            span,_=boundary(q,t,reader,g)
            label=int(bool(span) and norm(span) in {norm(a) for a in r["gold"]})
            item=(x,label,int(bool(r["gold"])),reader["margin"],bool(span))
            split=r["group"]%5
            if split>=3 or key=="science" and split==2: train.append(item)
            elif k==key:
                if split==(1 if key=="science" else 2): cal.append(item)
                else: test.append(item)
        rank=logistic([(x,y) for x,y,*_ in train],4)
        related=logistic([(x,possible) for x,_,possible,*_ in train],3)
        floor={"science":.1,"numeric":.8,"general":1.0}[key]
        minimum=.55 if key=="science" else .42 if ed=="std" else .5
        def chosen(group):
            return [(predict(rank,x),y) for x,y,_,m,present in group if present and m>=floor
                    and (m>=3 or predict(related,x)>=minimum or x[5])]
        pairs=chosen(cal)
        curve,loss=calibration(pairs)
        result[key]=dict(rank=rank,answerable=related,floor=floor,minimum=minimum,calibration=curve,
                         brier=loss,samples=[len(train),len(pairs),len(test)])
        validation += [(calibrated(p,curve),y) for p,y in chosen(test)]
        print(ed,key,result[key]["samples"],"loss",loss)
    result["validation"]=[]
    for b in range(10):
        rows=[r for r in validation if min(9,int(r[0]*10))==b]
        if rows: result["validation"].append([sum(col)/len(rows) for col in zip(*rows)]+[len(rows)])
    Path(f"confidence927-{ed}.json").write_text(json.dumps(result,indent=2)+"\n")

if __name__=="__main__": train(sys.argv[1])
