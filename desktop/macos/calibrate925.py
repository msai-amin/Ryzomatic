"""Compare calibration on old predictions. Final question IDs are excluded."""
from pathlib import Path
import sys,csv,json
sys.path.insert(0,str(Path(__file__).resolve().parent))
import numpy as np
from fit923 import isotonic
from precision924 import calibrated

def beta(data):
    p,y=np.array(data).T
    x=np.stack([np.log(np.maximum(p,1e-6)),-np.log(np.maximum(1-p,1e-6)),np.ones(len(p))],axis=1)
    w=np.array([1.,1.,0.])
    for _ in range(30):
        pred=1/(1+np.exp(-x@w))
        w-=np.linalg.solve(x.T@(x*(pred*(1-pred))[:,None])+np.eye(3),x.T@(pred-y)+w)
        w[:2]=w[:2].clip(0)
    return {"beta":w.tolist()}

for ed in ("std","pro"):
    with open("results924-"+ed+".csv") as f:
        rows=[(float(r["confidence"]),int(r["exact"])) for r in csv.DictReader(f) if r["refused"]=="0"]
    np.random.default_rng(925).shuffle(rows)
    n=len(rows)//5
    train,test,conformal=rows[2*n:],rows[n:2*n],rows[:n]
    models=[{"curve":t} for t in [.5,.75,1.,1.25,1.5,2.]]+[{"curve":isotonic(train)},beta(train)]
    losses=[sum((calibrated(x,m)-y)**2 for x,y in test)/n for m in models]
    model=models[np.argmin(losses)]
    residual=sorted(abs(calibrated(x,model)-y) for x,y in conformal)
    model["radius"]=residual[min(n-1,int(np.ceil(.90*(n+1)))-1)]
    model["developmentBrier"]=losses
    print(ed,losses,"selected",np.argmin(losses),"radius",model["radius"])
    bins=[]
    for i in range(10):
        group=[(calibrated(x,model),y) for x,y in conformal if min(9,int(calibrated(x,model)*10))==i]
        if group:
            bins.append([sum(x for x,y in group)/len(group),sum(y for x,y in group)/len(group),len(group)])
    model["validation"]=bins
    Path("confidence925-"+ed+".json").write_text(json.dumps(model,indent=2)+"\n")
