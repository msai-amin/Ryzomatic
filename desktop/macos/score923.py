"""Paired scores on the frozen sample. Accept only known, ordered IDs."""
import csv,json,sys,time
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier,decide
from arbitrate import options,choose
from evidence923 import resolve
from fit923 import norm

ed=sys.argv[1]
next_version="--925" in sys.argv
latest=next_version or "--924" in sys.argv
if latest:
    import copy
    if next_version:
        from precision925 import decide925
        fit=json.loads(Path("confidence925-"+ed+".json").read_text())
    from precision924 import decide924
    profile=json.loads(Path("confidence-"+ed+".json").read_text())
root=Path(".build/925/data" if next_version else ".build/924/data" if latest else ".build/923/data")
std=Verifier(".build/921")
v=std if ed=="std" else Verifier(".build/922/proModels")
cal=json.loads(Path("calibration-std.json").read_text())
if ed=="pro": cal.update(json.loads(Path("calibration-pro.json").read_text()))
policy=json.loads(Path("policy-"+ed+".json").read_text())
path=root/"frozen"/("qwen3-8b.json" if ed=="pro" else "llama3.2-1b.json")
ids=json.loads(Path("questions925.json" if next_version else "questions924.json" if latest else "questions923.json").read_text())
pages=[p for a in json.loads((root/"dev-v2.0.json").read_text())["data"] for p in a["paragraphs"]]
i=0
deadline=time.monotonic()+5400
with open(("results925-" if next_version else "results924-" if latest else "results923-")+ed+".csv","w",newline="") as f:
    w=csv.writer(f,lineterminator="\n")
    w.writerow("id missing exact921 refused921 exact922 refused922 exact refused trace confidence category".split() + (["exact923","refused923"] if latest else [])+(["exact924","refused924"] if next_version else []))
    while i<len(ids):
        rows=json.loads(path.read_text())
        if i>=len(rows):
            if time.monotonic()>deadline: raise TimeoutError
            time.sleep(3)
            continue
        for r in rows[i:]:
            assert ids[i]==r["id"]
            page=pages[r["index"]]
            q=next(q for q in page["qas"] if q["id"]==r["id"])
            gold={norm(a["text"]) for a in q["answers"]}
            query,text,proposal=q["question"][:800],page["context"][:1800],r.get("span","")
            a=decide(std.check(query,[text]),proposal,3)
            opts=options(v,query,[text],proposal)
            b=choose(opts,policy)["answer"]
            previous=resolve(v,query,[text],proposal,policy,cal,copy.deepcopy(opts) if latest else opts)
            decision=decide924(v,query,[text],proposal,policy,cal,profile,copy.deepcopy(opts)) if latest else previous
            prior=decision["answer"]
            if next_version:
                decision=decide925(v,query,[text],proposal,policy,cal,profile,fit,opts)
            prev=previous["answer"]
            c=decision["answer"]
            flags=[n for s in (a,b,c) for n in (int(bool(s) and norm(s) in gold),int(not s))]
            w.writerow([r["id"],int(q["is_impossible"]),*flags,int(bool(c) and c in text),
                        round(decision["confidence"],6),decision["category"]]+([int(bool(prev) and norm(prev) in gold),int(not prev)] if latest else [])+([int(bool(prior) and norm(prior) in gold),int(not prior)] if next_version else []))
            i+=1
            if i%50==0: f.flush()
print(ed,i)
