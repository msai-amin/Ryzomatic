"""Fit scientific passage reliability on training-only evidence, including mismatched evidence."""
import json,tarfile,zipfile,sys,random
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier

ed=sys.argv[1]
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
base=Path(".build/921/data")
rng=random.Random(927)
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
# Cache reader outputs only in the local experiment; never ship source text.
with Path(f".build/927/scholar-{ed}.jsonl").open("w") as out:
    for i,(q,text,gold) in enumerate(data):
        for source,positive in [(text,True)]+([(data[i-1][1],False)] if i%3==0 else []):
            source=source[:1800]
            row=dict(q=q,context=source,gold=[gold] if positive else [],reader=v.span(q,source),group=i)
            print(json.dumps(row),file=out)
        if i%100==99: print(ed,i+1,flush=True)
