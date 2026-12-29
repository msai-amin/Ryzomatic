"""Compare cached development generations; no access to the final labels."""
import csv, json, resource, statistics, sys, time
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier
from precision925 import decide925
from fit923 import norm

def read(path): return json.loads(Path(path).read_text())
base=Path(".build/923/data")
pages=[p for article in read(base/"dev-v2.0.json")["data"] for p in article["paragraphs"]]
excluded=set(read("questions925.json"))
order=None
with open("trials925.csv","w",newline="") as file:
    out=csv.writer(file,lineterminator="\n")
    out.writerow("reader generator exact refused attempted median_generation_s verification_s process_peak_bytes".split())
    for ed in ["std","pro"]:
        v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
        cal=read("calibration-std.json")
        if ed=="pro": cal.update(read("calibration-pro.json"))
        args=[read("policy-"+ed+".json"),cal,read("confidence-"+ed+".json"),read("confidence925-"+ed+".json")]
        for path in sorted((base/"trial").glob("*.json")):
            rows=read(path)
            ids=[r["id"] for r in rows]
            if order is None: order=ids
            assert order==ids and len(ids)==20 and not excluded.intersection(ids)
            assert sum(r["impossible"] for r in rows)==10
            exact=refused=attempted=0
            start=time.monotonic()
            for r in rows:
                p=pages[r["index"]]
                q=next(q for q in p["qas"] if q["id"]==r["id"])
                answer=decide925(v,q["question"],[p["context"][:1800]],r.get("span",""),*args)["answer"]
                if q["is_impossible"]: refused+=int(not answer)
                else:
                    attempted+=int(bool(answer))
                    exact+=int(bool(answer) and norm(answer) in {norm(a["text"]) for a in q["answers"]})
            out.writerow([ed,path.stem,exact,refused,attempted,round(statistics.median(r["duration"] for r in rows),4),
                          round(time.monotonic()-start,4),resource.getrusage(resource.RUSAGE_SELF).ru_maxrss])
            file.flush()
