"""Offline evaluation of generator-backed evidence. No score affects retrieval."""
import hashlib
import json
import math
from pathlib import Path
import re
import sys
import zipfile

import blend933
import academic933
import ceiling933
import draftgate933
import fallback933
import guard933
import reference933
import release933
import weak933
from evidence933 import reader_signals
from precision927 import evidence_unit,words,STOP,NEG
from pro928 import probe
from disjoint933 import exclusions,key
from benchmark927 import normalized
from fresh933 import ROOT,digest
from score928 import BASE,load,norm

SCIENCE_MANIFEST = "93c83f3acf6e69f1bb6a3b0af6bec5492dff92b864d15bbaa8a1c1bb7bd8d8e7"


def science(count=200):
    archive = Path(".build/921/data/sciq.zip")
    if hashlib.sha256(archive.read_bytes()).hexdigest()!="7f3312f6ac6b09970b32942d106a8c44ec0dad46a0369f17d635aff8e348a87c":
        raise ValueError("Changed SciQ archive")
    with zipfile.ZipFile(archive) as z:
        data = json.loads(z.read("SciQ dataset-2 3/valid.json"))
    _,questions,docs = exclusions()
    for article in load(ROOT/"train-v2.0.json")["data"]:
        for page in article["paragraphs"]:
            questions.update(key(q["question"]) for q in page["qas"])
            docs.add(digest(normalized(page["context"][:1800])))
    rows = []
    for r in sorted(data,key=lambda r:digest(r["question"])):
        q,text,answer = r["question"],r["support"],r["correct_answer"]
        doc = digest(normalized(text))
        if (not norm(answer) or len(text)>1800 or not text.strip() or len(q)>800
                or doc in docs or key(q) in questions):
            continue
        match = re.search(r"(?<!\w)"+re.escape(answer)+r"(?!\w)",text,re.I)
        if not match:
            continue
        questions.add(key(q))
        docs.add(doc)
        rows.append((dict(id=digest(q),question=q,answers=[dict(text=match[0])]),text,""))
        if len(rows)==count:
            return rows
    raise ValueError("Insufficient fresh passages")


def audit_splits():
    # Count the entire prior SQuAD dev source as exposed, including the
    # regression replay. Only the separate validation sources are holdouts.
    seen = {}

    def add(split,q,text,title):
        for kind,value in (("query",q["question"]),("passage",text),("title",title)):
            token = key(value)
            if token and seen.setdefault((kind,token),split)!=split:
                raise ValueError(f"Shared {kind} in {split}")

    for doc in load(BASE/"dev-v2.0.json")["data"]:
        for page in doc["paragraphs"]:
            for q in page["qas"]:
                add("development",q,page["context"][:1800],doc["title"])
    for split,groups in blend933.splits().items():
        for group in groups.values():
            for row in group:
                add(split,*row)
    for domain in ("reference","narrative"):
        for split,group in weak933.partition(weak933.screened(domain)[0]).items():
            for row in group:
                add(split,*row)
    cases = science()
    if digest(json.dumps(cases,sort_keys=True))!=SCIENCE_MANIFEST:
        raise ValueError("Changed science manifest")
    for row in cases:
        add("science",*row)
    print("No shared normalized questions, passages or titles across validation splits")


def signals(v,q,text,draft,a,b,d):
    """Post-selection only. No label, ID or source collection is a feature."""
    span = d["answer"]
    if not span or span not in text or not draft or draft not in text:
        raise ValueError("Expected literal answer and generator evidence")
    line,_ = evidence_unit(q,text,span)
    evidence = probe(v,q,text,draft,a,span,fields={"delta","nearby_support"})
    local = v.span(q,line) if line!=text else a
    other = v.secondary(q,line) if line!=text else b
    question = words(q)-STOP
    terms = words(span)-STOP
    x = {k:float(evidence[k]) for k in ("supporting","conflict","quoted_support",
         "quoted_conflict","relevance","delta","nearby_support","nearby_conflict")}
    x.update(answerability=d["answerability"],length=math.log1p(len(span.split())),
             draft_match=float(norm(draft)==norm(span)),
             coverage=len(question & words(line))/max(1,len(question)),
             copy=len(terms & question)/max(1,len(terms)),
             negation=float(bool(words(line)&NEG)!=bool(words(q)&NEG)),
             repeated=float(text.count(span)>1),numeric=float(any(c.isdigit() for c in span)),
             isolated=float(line!=text))
    for prefix,left,right in (("full",a,b),("local",local,other)):
        gaps = reader_signals(left,right,span)["competition"]
        for i,reader in enumerate((left,right)):
            label = prefix+str(i)
            x[label+"_gap"] = gaps[i]
            x[label+"_margin"] = min(16.,max(-12.,reader["margin"]))/6
            x[label+"_match"] = float(reader["margin"]>0 and norm(reader["span"])==norm(span))
    return x


def frozen(name):
    if name in ("925","926"):
        pages = [doc["title"].replace("_"," ") for doc in load(BASE/"dev-v2.0.json")["data"]
                 for _ in doc["paragraphs"]]
        if name=="925":
            titles = [doc["title"].replace("_"," ") for doc in load(BASE/"dev-v2.0.json")["data"]]
            # Screening only: fit on development questions, never replay labels.
            scores = academic933.records("pro",name)
        else:
            scores = release933.rows(ROOT/"fallback-pro.csv")
        for row,(group,k,q,t,gold,draft,a,b) in zip(scores,academic933.general("pro",name),strict=True):
            if row["id"]!=k:
                raise ValueError("Misaligned readers")
            if name=="925":
                if not row["x"] or row["p"]>=.9:
                    continue
                title = titles[group]
            else:
                if row["refused"]=="1" or float(row["confidence"])>=.9:
                    continue
                title = pages[group]
            if draft:
                yield k,q,t,title,draft,a,b,gold,row if name=="926" else None
        return
    if name.startswith("weak-"):
        domain = name[5:]
        rows,readers = weak933.screened(domain)
        drafts = blend933.checked(ROOT/f"weak-drafts-{domain}.json",weak933.PINS[domain][2])["drafts"]
        scores = {r["id"]:r for split in ("development","validation")
                  for r in ceiling933.batch(domain,split)[1]}
    else:
        readers = {}
        if name in blend933.MANIFEST:
            groups = blend933.splits()[name]
            rows = groups["reference"]+groups["narrative"]
            drafts = blend933.checked(blend933.target(name),blend933.DRAFTS[name])["drafts"]
        else:
            rows,drafts = reference933.frozen(int(name))
        scores = {r["id"]:r for data in blend933.snapshots(name).values() for r in data[1]}
    for item,t,title in rows:
        k = item["id"]
        row = scores.get(k)
        if not row or not row["answer"] or row["confidence"]>=.9 or not drafts[k]:
            continue
        a,b = readers.get(k,(None,None))
        yield k,item["question"][:800],t,title,drafts[k],a,b,None,row


def extract(name):
    if name not in ("925","926","weak-reference","weak-narrative",*blend933.MANIFEST,
                    *map(str,range(len(reference933.FROZEN)))):
        raise ValueError("Unknown evidence set")
    path = ROOT/f"support-{name}.jsonl"
    if path.exists():
        raise FileExistsError(path)
    v,forecast = weak933.engine()
    n = 0
    with path.with_suffix(".tmp").open("w") as out:
        for k,q,t,title,draft,a,b,gold,row in frozen(name):
            a,b = a or v.span(q,t),b or v.secondary(q,t)
            d = forecast(q,t,title,a,b,draft,fallback933)
            if row is not None:
                if (not math.isclose(d["confidence"],float(row["confidence"]),abs_tol=1e-9)
                        or ("answer" in row and digest(d["answer"])!=row["answer"])):
                    raise ValueError("Changed answer or confidence")
            if not d["answer"] or d["confidence"]>=.9:
                continue
            x = signals(v,q,t,draft,a,b,d)
            result = dict(id=k,p=d["confidence"],x=x,answer=digest(d["answer"]))
            if name=="925":
                result.update(y=int(norm(d["answer"]) in map(norm,gold)),
                              query=digest(key(q)),document=digest(key(title)))
            print(json.dumps(result,allow_nan=False),file=out)
            n+=1
            if n%100==0:
                print(name,n,flush=True)
    path.with_suffix(".tmp").rename(path)
    print(name,n,hashlib.sha256(path.read_bytes()).hexdigest(),flush=True)


def gate_scores():
    # Rebuild the draft-gate starting probabilities absent from older caches.
    _,predict = weak933.engine()
    scores = {}
    for name in ("925","weak-reference","weak-narrative"):
        path = ROOT/f"support-{name}.jsonl"
        rows = {r["id"]:r for r in map(json.loads,path.read_bytes().splitlines())}
        for k,q,t,title,draft,a,b,_,_ in frozen(name):
            if k not in rows:
                continue
            r = predict(q,t,title,a,b,draft,draftgate933)
            old = rows.pop(k)
            if (k in scores or digest(r["answer"])!=old["answer"]
                    or not old["p"]<=r["confidence"]<.9):
                raise ValueError("Changed draft-gate decision")
            scores[k] = r["confidence"]
        if rows:
            raise ValueError("Incomplete draft-gate predictions")
        print(name,len(scores),flush=True)
    path = ROOT/"support-gate.json"
    with path.open("x") as out:
        json.dump(scores,out,allow_nan=False)
    print(hashlib.sha256(path.read_bytes()).hexdigest())


def check_science():
    rows = science()
    if digest(json.dumps(rows,sort_keys=True))!=SCIENCE_MANIFEST:
        raise ValueError("Changed science manifest")
    drafts = blend933.checked(ROOT/"support-science.json",
                          "4721ebacab564dc1654228116ae63dc07dbc97549288488b83366589d66ea3e6")["drafts"]
    if list(drafts)!=[q["id"] for q,_,_ in rows]:
        raise ValueError("Unpaired SciQ drafts")
    results = [[],[],[]]
    evidence = []
    v,forecast = weak933.engine()
    for q,t,title in rows:
        k,question = q["id"],q["question"]
        draft = drafts[k]
        if draft not in t:
            raise ValueError("Untraced draft")
        a,b = v.span(question,t),v.secondary(question,t)
        for batch,trial in zip(results,(guard933,fallback933,draftgate933),strict=True):
            d = forecast(question,t,title,a,b,draft,trial)
            span,p = d["answer"],d["confidence"]
            if span not in t:
                raise ValueError("Untraced science answer")
            if trial is fallback933 and span and draft and p<.9:
                evidence.append(dict(id=k,answer=digest(span),p=p,x=signals(v,question,t,draft,a,b,d)))
            batch.append(dict(id=k,answer=digest(span) if span else "",confidence=p,
                              exact=int(bool(span) and norm(span)==norm(q["answers"][0]["text"])),
                              attempted=bool(span),refusal=False))
    path = ROOT/"support-science-results.json"
    with path.open("x") as out:
        json.dump([results,evidence],out,allow_nan=False)
    print(hashlib.sha256(path.read_bytes()).hexdigest())


if __name__=="__main__":
    if sys.argv[1:]==["science"]:
        check_science()
    elif sys.argv[1:]==["audit"]:
        audit_splits()
    elif sys.argv[1:]==["gate"]:
        gate_scores()
    elif sys.argv[1:]==["collect"]:
        cases = science()
        print("SciQ sample",digest(json.dumps(cases,sort_keys=True)),flush=True)
        reference933.collect_drafts(cases,ROOT/"support-science.json")
    else:
        for name in sys.argv[1:]:
            extract(name)
