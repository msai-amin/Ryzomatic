"""Offline intake for 9,500 blinded text tasks and 500 human-graded PDF questions."""
import hashlib,json,sys,tarfile,zipfile
from collections import Counter
from pathlib import Path

ROOT=Path(".build/927/review")
QUOTAS={"answerable":2500,"unanswerable":2000,"false-premise":1500,"claim":1000,
        "science":1000,"numeric":750,"multi":750,"pdf":500}
def digest(raw): return hashlib.sha256(raw).hexdigest()
def normalized(text): return " ".join(text.casefold().split())
def pdf_queue():
    files=sorted(Path(".build/927/papers").glob("*.pdf"))
    if len(files)!=100: raise ValueError("Expected exactly 100 papers")
    return [dict(id=f"{p.stem}:{slot}",file=p.name,sha256=sha,page=0,question="",answer="",quote="",reviewed=False)
            for p in files for sha in [digest(p.read_bytes())] for slot in range(1,6)]

def review(create=False):
    path=ROOT/"labels.json"
    queue=pdf_queue()
    if create and not path.exists():
        ROOT.mkdir(parents=True,exist_ok=True)
        with path.open("x") as out: json.dump(queue,out,indent=2)
    rows=json.loads(path.read_text())
    seen=set()
    for row,expected in zip(rows,queue,strict=True):
        if any(row[field]!=expected[field] for field in ("id","file","sha256")):
            raise ValueError("Paper changed: "+expected["id"])
        q=normalized(row["question"])
        if row["reviewed"] is not True: continue
        if not q or q in seen or type(row["page"])!=int or row["page"]<1 or not row["answer"].strip() or row["answer"] not in row["quote"]:
            raise ValueError("Incomplete or duplicate PDF label: "+row["id"])
        seen.add(q)
    return seen

def development():
    """Block prior question text and verbatim source excerpts, including training rows."""
    base=Path(".build/921/data")
    questions,docs=set(),set()
    def add(q,t):
        questions.add(normalized(q))
        docs.add(digest(normalized(t[:1800]).encode()))
    for article in json.loads((base/"dev-v2.0.json").read_text())["data"]:
        for p in article["paragraphs"]:
            for q in p["qas"]: add(q["question"],p["context"])
    with tarfile.open(base/"qasper.tgz") as f:
        for split in ("dev","train"):
            for p in json.load(f.extractfile(f"qasper-{split}-v0.3.json")).values():
                for q in p["qas"]:
                    for a in q["answers"]: add(q["question"]," ".join(a["answer"].get("evidence",[])))
    with tarfile.open(base/"scifact.tgz") as f:
        for p in map(json.loads,f.extractfile("data/corpus.jsonl")): add(""," ".join(p["abstract"]))
        for split in ("dev","train"):
            for c in map(json.loads,f.extractfile("data/claims_"+split+".jsonl")): add(c["claim"],"")
    with zipfile.ZipFile(base/"sciq.zip") as f:
        for split in ("test","train"):
            for r in json.loads(f.read("SciQ dataset-2 3/"+split+".json")): add(r["question"],r["support"] or "")
    return questions,docs

def validate(rows,questions,blocked,quotas=QUOTAS):
    counts=Counter()
    seen=set()
    for r in rows:
        task=r["task"]
        q=normalized(r["question"])
        if task=="pdf" or task not in quotas or not q or q in questions or len(r["question"])>800:
            raise ValueError("Invalid or reused question")
        if not r["id"] or r["id"] in seen or r["reviewed"] is not True:
            raise ValueError("Duplicate or unreviewed case")
        seen.add(r["id"])
        questions.add(q)
        docs=r["sources"]
        if not 1<=len(docs)<=10 or (task=="multi" and len(docs)<2) or (task=="claim" and len(docs)!=1):
            raise ValueError("Invalid source count")
        keys=set()
        for src in docs:
            t=src["text"]
            h=digest(normalized(t).encode())
            if not t.strip() or len(t)>1800 or h in blocked or h in keys or src["document"] in blocked:
                raise ValueError("Missing, duplicate, too long or reused evidence: "+r["id"])
            if len(src["document"])!=64 or any(c not in "0123456789abcdef" for c in src["document"]):
                raise ValueError("Expected SHA-256 of complete source document")
            keys.add(h)
        if task=="multi" and len({s["document"] for s in docs})<2: raise ValueError("Repeated source document")
        gold=r["answers"]
        if task in ("false-premise","unanswerable"):
            valid=gold==[]
        elif task=="claim":
            valid=gold in (["entailment"],["neutral"],["contradiction"])
        else:
            valid=isinstance(gold,list) and gold and all(a.strip() and any(a in d["text"] for d in docs) for a in gold)
        if not valid: raise ValueError("Invalid reference: "+r["id"])
        counts[task]+=1
    if counts!={k:n for k,n in quotas.items() if k!="pdf"}: raise ValueError(f"Wrong task counts: {counts}")

def freeze(quotas=QUOTAS, lockname='frozen.sha256'):
    reviewed=review()
    if len(reviewed)!=quotas["pdf"]: raise ValueError("PDF review incomplete")
    labels=ROOT/"labels.json"
    corpus=ROOT/"independent.jsonl"
    rows=list(map(json.loads,corpus.read_text().splitlines()))
    questions,blocked=development()
    registry=ROOT/"development-sha256.txt"
    exclusions=set(registry.read_text().splitlines())
    if not exclusions or any(len(k)!=64 for k in exclusions): raise ValueError("Missing development fingerprint inventory")
    blocked.update(exclusions)
    validate(rows,questions|reviewed,blocked,quotas)
    key=digest(b"".join(bytes.fromhex(digest(p.read_bytes())) for p in (labels,corpus,registry)))
    lock=ROOT/lockname
    if lock.exists():
        if lock.read_text().strip()!=key: raise ValueError("Frozen evaluation has changed")
    else:
        with lock.open("x") as f: print(key,file=f)
    # Only the evaluation harness compares references. Never include labels in model prompts.
    return key

if __name__=="__main__":
    if "--prepare" in sys.argv:
        print(len(review(True)),"of",QUOTAS["pdf"],"reviewed")
    elif "--pdf" in sys.argv:
        if len(review())!=500: sys.exit("Incomplete PDF review")
    else: print(freeze())
