import csv, hashlib, json
from pathlib import Path

old = {row["question_id"] for row in csv.DictReader(open("results-0.9.2.csv"))}
for split in ("921/data/calibration","921/data/holdout","922/data/fresh","922/data/final"):
    old.update(r["id"] for r in json.loads((Path(".build")/split/"llama3.2-1b.json").read_text()))
pages = json.loads(Path(".build/923/data/dev-v2.0.json").read_text())["data"]
questions = [q for a in pages for p in a["paragraphs"] for q in p["qas"] if q["id"] not in old]
ids = []
for flag in (False, True):
    group = [q["id"] for q in questions if q["is_impossible"]==flag]
    ids.extend(sorted(group,key=lambda k:hashlib.sha256(("923:"+k).encode()).digest())[:500])
assert len(set(ids)) == 1000 and not old.intersection(ids)
out = Path("questions923.json")
if out.exists():
    assert ids == json.loads(out.read_text())
else:
    out.write_text(json.dumps(ids,indent=2)+"\n")
print(len(old),len(ids),hashlib.sha256(out.read_bytes()).hexdigest())
