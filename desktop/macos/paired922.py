"""Export flags, not passages or generated answers. Re-evaluate previous policy on the same IDs."""
import csv,json,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier,decide
import re

def norm(s):
    return " ".join(w for w in re.sub(r"[^\w\s]", "", s.lower()).split() if w not in {"a","an","the"})
root = Path(".build/922")
folder = root/"data/final"
pages = [p for a in json.loads((root/"data/dev-v2.0.json").read_text())["data"] for p in a["paragraphs"]]
questions = {q["id"]:q for p in pages for q in p["qas"]}
v = Verifier(".build/921")
cache = {}
ranks = json.loads((folder/"retrieval.json").read_text())
with open("paired-0.9.2.2.csv","w",newline="") as f:
    writer = csv.writer(f,lineterminator="\n")
    writer.writerow(["edition","id","missing","rank","raw_exact","old_exact","old_refusal","exact","refused","trace","confidence","reason"])
    for ed,model in [("std","llama3.2-1b"),("pro","qwen3-8b")]:
        old = json.loads((folder/(model+".json")).read_text())
        now = json.loads((root/(ed+".json")).read_text())
        for row,new in zip(old,now,strict=True):
            key = row["id"]
            assert new["id"]==key
            q = questions[key]
            if key not in cache:
                cache[key] = v.check(q["question"],[pages[row["index"]]["context"][:1800]])
            proposed = row.get("span","")
            previous = decide(cache[key],proposed,3)
            gold = {norm(a["text"]) for a in q["answers"]}
            writer.writerow([ed,key,int(row["impossible"]),ranks.get(key,""),
                             int(bool(proposed) and norm(proposed) in gold),
                             int(bool(previous) and norm(previous) in gold),int(not previous),
                             int(new["exact"]),int(new["refused"]),int(new["trace"]),
                             round(new["confidence"],6),new["reason"]])
