import csv, hashlib, json, sys
from pathlib import Path

old = {row["question_id"] for row in csv.DictReader(open("results-0.9.2.csv"))}
for split in ("921/data/calibration","921/data/holdout","922/data/fresh","922/data/final"):
    old.update(r["id"] for r in json.loads((Path(".build")/split/"llama3.2-1b.json").read_text()))
current = "926" if "--926" in sys.argv else "925" if "--925" in sys.argv else "924" if "--924" in sys.argv else "923"
if current == "926": old.update(json.loads(Path("questions925.json").read_text()))
if current in ("925","926"): old.update(json.loads(Path("questions924.json").read_text()))
if current in ("924","925","926"): old.update(json.loads(Path("questions923.json").read_text()))
count = 1500 if current in ('926','925') else 1000 if current=="924" else 500
pages = json.loads(Path(".build/923/data/dev-v2.0.json").read_text())["data"]
questions = [q for a in pages for p in a["paragraphs"] for q in p["qas"] if q["id"] not in old]
ids = []
for flag in (False, True):
    group = [q["id"] for q in questions if q["is_impossible"]==flag]
    ids.extend(sorted(group,key=lambda k:hashlib.sha256((current+":"+k).encode()).digest())[:count])
assert len(set(ids)) == 2*count and not old.intersection(ids)
out = Path("questions"+current+".json")
if out.exists():
    assert ids == json.loads(out.read_text())
else:
    out.write_text(json.dumps(ids,indent=2)+"\n")
print(len(old),len(ids),hashlib.sha256(out.read_bytes()).hexdigest())
