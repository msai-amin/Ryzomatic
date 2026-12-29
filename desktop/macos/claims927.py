"""Train on labeled claims excluding all development evidence and cited documents."""
import csv,json,sys,tarfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit926 import logistic
from verify import Verifier
from science927 import signals,classify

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
with tarfile.open(".build/921/data/scifact.tgz") as archive:
    blocked={str(k) for c in map(json.loads,archive.extractfile("data/claims_dev.jsonl"))
             for k in [*c["cited_doc_ids"],*c["evidence"]]}
training=[r for r in train if r[0] not in blocked]
print(len(training),"training,",len(dev),"development",flush=True)
support,related=[],[]
for i,(key,_,claim,proof,y) in enumerate(training):
    x=signals(v,claim,proof)
    support.append((x,y))
    related.append((x,1))
    other=next(r for r in training[i+1:]+training[:i] if r[0]!=key)
    related.append((signals(v,other[2],proof),0))
fit=dict(support=logistic(support,3),related=logistic(related,2))
Path("science927.json").write_text(json.dumps(fit,indent=2)+"\n")
with open("claims927.csv","w",newline="") as f:
    writer=csv.writer(f,lineterminator="\n")
    writer.writerow(["group","id","target","decision","correct"])
    for name,rows in [("development",dev)]:
        n=0
        for key,idx,claim,proof,y in rows:
            scores=classify(v,claim,proof,fit)
            top=max(scores,key=scores.get)
            label="entailment" if y else "contradiction"
            writer.writerow([name,idx,label,top,int(top==label)])
            n+=int(top==label)
        print(name,n,len(rows))
