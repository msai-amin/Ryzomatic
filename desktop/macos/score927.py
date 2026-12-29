"""One row per frozen ID. Never score a partial or out-of-order pair."""
import csv,json,sys,time
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier
from fit923 import norm
from precision927 import decide927

ed=sys.argv[1]
base=Path(".build/926/data")
model="llama3.2-1b" if ed=="std" else "qwen3-8b"
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
fit=json.loads(Path(f"confidence927-{ed}.json").read_text())
pages=[p for a in json.loads((base/"dev-v2.0.json").read_text())["data"] for p in a["paragraphs"]]
ids=json.loads(Path("questions926.json").read_text())
proposals=[]
deadline=time.monotonic()+5400
with open(f"results926-{ed}.csv") as f: prior=list(csv.DictReader(f))
assert [r["id"] for r in prior]==ids
with (base/f"paired-{ed}.jsonl").open() as source, open(f"results927-{ed}.csv","w",newline="") as out:
    w=csv.writer(out,lineterminator="\n")
    w.writerow("id missing exact923 refused923 exact924 refused924 exact925 refused925 exact926 refused926 exact refused trace confidence category proposedExact outcome reason".split())
    for i,key in enumerate(ids):
        while True:
            cursor=source.tell()
            line=source.readline()
            if line.endswith("\n"): break
            if time.monotonic()>deadline: raise TimeoutError
            source.seek(cursor)
            time.sleep(2)
        pair=json.loads(line)
        if i>=len(proposals): proposals=json.loads((base/"frozen"/(model+".json")).read_text())
        r=proposals[i]
        assert pair["id"]==key==r["id"]
        p=pages[r["index"]]
        q=next(q for q in p["qas"] if q["id"]==key)
        text=p["context"][:1800]
        g=r.get("span","")
        gold={norm(a["text"]) for a in q["answers"]}
        d=decide927(v,q["question"][:800],[text],g,fit,reader=pair["reader"])
        span=d["answer"]
        assert not span or span in text
        outcome="abstained" if not span else "kept" if span==g else "replaced" if g else "extracted"
        w.writerow([key,int(q["is_impossible"]),*pair["prior"],prior[i]["exact"],prior[i]["refused"],int(bool(span) and norm(span) in gold),
                    int(not span),int(bool(span) and span in text),round(d["confidence"],6),
                    d["category"],int(bool(g) and norm(g) in gold),outcome,d["reason"]])
        if (i+1)%100==0: out.flush()
print(ed,len(ids))
