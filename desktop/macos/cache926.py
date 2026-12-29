"""Collect on-device reader candidates on the development corpus, never final answers."""
import json,sys,time,resource
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier

ed=sys.argv[1]
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
base=Path(".build/925/data")
docs=json.loads((base/"dev-v2.0.json").read_text())["data"]
pages=[p for d in docs for p in d["paragraphs"]]
rows=json.loads((base/"frozen/llama3.2-1b.json").read_text())
assert not set(r["id"] for r in rows).intersection(json.loads(Path("questions926.json").read_text()))
with open(f".build/926/dev-{ed}.jsonl","w") as out:
    for i,row in enumerate(rows):
        p=pages[row["index"]]
        q=next(q for q in p["qas"] if q["id"]==row["id"])
        t=time.monotonic()
        result=v.span(q["question"][:800],p["context"][:1800])
        print(json.dumps(dict(id=row["id"],prediction=result,elapsed=time.monotonic()-t,
                              peak=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)),file=out)
        if (i+1)%100==0:
            out.flush()
            print(ed,i+1,flush=True)
