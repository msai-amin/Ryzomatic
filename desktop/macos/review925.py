"""Build the local review queue without populating or overwriting human labels."""
import hashlib,json,sys
from pathlib import Path

papers=sorted(Path(".build/925/papers").glob("*.pdf"))
if len(papers)!=100: raise ValueError("Expected exactly 100 papers")
file=Path("review925.json")
def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()

rows=[]
for p in papers:
    for slot in (1,2):
        if slot==1 and p.stem in {"1706.03762","1810.04805"}: continue
        rows.append(dict(id=f"{p.stem}:{slot}",file=p.name,source="https://arxiv.org/pdf/"+p.stem,
                         sha256=digest(p),question="",answer="",quote="",page=0,reviewed=False))
if not file.exists():
    with file.open("x") as stream:
        json.dump(rows,stream,indent=2)
        stream.write("\n")
    print("Created",len(rows),"ungraded prompts. Fill question, literal answer, verbatim quote, 1-based PDF page and reviewed.")
else:
    labels=json.loads(file.read_text())
    if len(labels)!=len(rows): sys.exit("Wrong prompt count")
    for actual,expected in zip(labels,rows):
        for field in ("id","file","sha256"):
            if actual[field]!=expected[field]: sys.exit("Changed fixture: "+expected["id"])
    valid=[r for r in labels if r["reviewed"] is True and type(r["page"]) is int and r["page"]>0 and
           r["question"].strip() and r["answer"].strip() and r["answer"] in r["quote"]]
    print(len(valid),"of",len(rows),"complete")
    if len(set(r["question"].strip().casefold() for r in valid))!=len(rows): sys.exit("Incomplete or repeated questions")
