"""Fit scientific passage reliability on training-only evidence, including mismatched evidence."""
import json,tarfile,zipfile,sys,random
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit926 import logistic
from fit923 import norm
from precision926 import candidates
from verify import Verifier

ed=sys.argv[1]
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
base=Path(".build/921/data")
rng=random.Random(926)
with tarfile.open(base/"qasper.tgz") as archive:
    papers=json.load(archive.extractfile("qasper-train-v0.3.json"))
    seen=set(json.load(archive.extractfile("qasper-dev-v0.3.json")))
    research=[]
    for key,p in papers.items():
        if key in seen: continue
        for q in p["qas"]:
            ans=q["answers"][0]["answer"]
            spans=ans.get("extractive_spans",[])
            if ans["evidence"] and len(spans)==1:
                research.append((q["question"]," ".join(ans["evidence"]),spans[0]))
                break
with zipfile.ZipFile(base/"sciq.zip") as archive:
    test={r["question"] for r in json.loads(archive.read("SciQ dataset-2 3/test.json"))}
    simple=[(r["question"],r["support"],r["correct_answer"]) for r in json.loads(archive.read("SciQ dataset-2 3/train.json"))
            if r["support"] and r["question"] not in test]
data=rng.sample(research,250)+rng.sample(simple,250)
rng.shuffle(data)
rank,related=[],[]
for i,(q,text,gold) in enumerate(data):
    for source,positive in [(text,True)]+([(data[i-1][1],False)] if i%3==0 else []):
        source=source[:1800]
        raw=v.span(q,source)
        rows=list(candidates(q,source,"",raw))
        if not rows: continue
        # A reader can identify the right passage without finding the answer boundary.
        related.append((rows[0]["features"],positive))
        for row in rows:
            rank.append((row["features"],positive and norm(row["span"])==norm(gold)))
    if (i+1)%100==0: print(ed,i+1,flush=True)
Path(f"scholar926-{ed}.json").write_text(json.dumps(dict(rank=logistic(rank,5),related=logistic(related,5)),indent=2)+"\n")
