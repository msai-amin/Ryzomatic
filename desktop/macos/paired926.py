"""Compute matched baselines once. Store candidate logits locally, not in the app."""
import copy, json, sys, time
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier
from arbitrate import options
from evidence923 import resolve
from precision924 import decide924
from precision925 import decide925
from fit923 import norm

def load(path):
    return json.loads(Path(path).read_text())

ed=sys.argv[1]
root=Path(".build/926/data")
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
cal=load("calibration-std.json")
if ed=="pro": cal.update(load("calibration-pro.json"))
policy=load(f"policy-{ed}.json")
profile=load(f"confidence-{ed}.json")
fit=load(f"confidence925-{ed}.json")
ids=load("questions926.json")
pages=[p for a in load(root/"dev-v2.0.json")["data"] for p in a["paragraphs"]]
source=root/"frozen"/("llama3.2-1b.json" if ed=="std" else "qwen3-8b.json")
i=0
deadline=time.monotonic()+5400
with (root/f"paired-{ed}.jsonl").open("w") as out:
    while i<len(ids):
        rows=load(source)
        if len(rows)==i:
            if time.monotonic()>deadline: raise TimeoutError
            time.sleep(3)
        for row in rows[i:]:
            assert row["id"]==ids[i]
            p=pages[row["index"]]
            q=next(q for q in p["qas"] if q["id"]==row["id"])
            text,query,g=p["context"][:1800],q["question"][:800],row.get("span","")
            gold={norm(a["text"]) for a in q["answers"]}
            args=(v,query,[text],g,policy,cal)
            raw=options(v,query,[text],g)
            decisions=[resolve(*args,copy.deepcopy(raw)),decide924(*args,profile,copy.deepcopy(raw)),
                       decide925(*args,profile,fit,raw)]
            prior=[n for d in decisions for n in (int(bool(d["answer"]) and norm(d["answer"]) in gold),int(not d["answer"]))]
            print(json.dumps(dict(id=row["id"],prior=prior,reader=v.span(query,text))),file=out)
            i+=1
            if i%100==0:
                print(ed,i,flush=True)
                out.flush()
