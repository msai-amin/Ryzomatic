import sys,tarfile,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import numpy as np
from verify import Verifier
from evidence923 import sci_features, scientific
v=Verifier(".build/921")
with tarfile.open(".build/921/data/scifact.tgz") as f:
    docs={str(d["doc_id"]):d["abstract"] for d in map(json.loads,f.extractfile("data/corpus.jsonl"))}
    for split in ("train","dev"):
        rows=[]
        for line in f.extractfile("data/claims_"+split+".jsonl"):
            c=json.loads(line)
            if not c["evidence"]: continue
            key,annotations=next(iter(c["evidence"].items()))
            a=annotations[0]
            proof=" ".join(docs[key][j] for j in a["sentences"])
            rows.append((c["claim"],proof,int(a["label"]=="SUPPORT")))
        if split=="train":
            x=np.array([sci_features(v.nli(p,q),q,p) for q,p,_ in rows])
            y=np.array([target for _,_,target in rows])
            w=np.zeros(x.shape[1])
            for _ in range(20):
                pred=1/(1+np.exp(-x@w))
                w-=np.linalg.solve(x.T@(x*(pred*(1-pred))[:,None])+np.eye(len(w)),x.T@(pred-y)+w)
            Path("science-weights.json").write_text(json.dumps(w.tolist())+"\n")
        else:
            correct=0
            for q,p,target in rows:
                s=scientific(v,q,p,w)
                correct+=max(s,key=s.get)==("entailment" if target else "contradiction")
            print("SciFact",len(rows),correct)
