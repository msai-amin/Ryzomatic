"""Scientific development split plus a marked historical regression extension."""
import csv,json,sys,tarfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit926 import logistic
from verify import Verifier
from science926 import signals,classify

v=Verifier(".build/921")
with tarfile.open(".build/921/data/scifact.tgz") as archive:
    docs={str(d["doc_id"]):d["abstract"] for d in map(json.loads,archive.extractfile("data/corpus.jsonl"))}
    def read(split):
        rows=[]
        for c in map(json.loads,archive.extractfile("data/claims_"+split+".jsonl")):
            if not c["evidence"]: continue
            key,annotations=next(iter(c["evidence"].items()))
            a=annotations[0]
            proof=" ".join(docs[key][j] for j in a["sentences"])
            rows.append((key,c["id"],c["claim"],proof,a["label"]=="SUPPORT"))
        return rows
    dev,train=read("dev"),read("train")
extra=train[:500-len(dev)]
hold={r[0] for r in dev+extra}
training=[r for r in train if r[0] not in hold]
print(len(training),"training,",len(dev),"development,",len(extra),"historical",flush=True)
support,related=[],[]
for i,(key,_,claim,proof,y) in enumerate(training):
    x=signals(v,claim,proof)
    support.append((x,y))
    related.append((x,1))
    other=next(r for r in training[i+1:]+training[:i] if r[0]!=key)
    related.append((signals(v,other[2],proof),0))
fit=dict(support=logistic(support,3),related=logistic(related,2))
Path("science926.json").write_text(json.dumps(fit,indent=2)+"\n")
with open("claims926.csv","w",newline="") as f:
    writer=csv.writer(f,lineterminator="\n")
    writer.writerow(["group","id","target","decision","correct"])
    for name,rows in [("development",dev),("historical",extra)]:
        n=0
        for key,idx,claim,proof,y in rows:
            scores=classify(v,claim,proof,fit)
            top=max(scores,key=scores.get)
            label="entailment" if y else "contradiction"
            writer.writerow([name,idx,label,top,int(top==label)])
            n+=int(top==label)
        print(name,n,len(rows))
