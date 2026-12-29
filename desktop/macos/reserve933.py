"""Separate offline generator checks. No calibration training on these sources."""
import hashlib
import json
import sys

import blend933
import disjoint933
import draftgate933
import fallback933
import fresh933
import guard933
import reference933
import support933
import transfer933
import weak933
from disjoint933 import key
from fresh933 import digest,ROOT

DRAFTS = ROOT/"reserve-drafts.json"
RESULTS = ROOT/"reserve-results.json"
SIZE = 96
SOURCE_HASH = "74cee3122843ec65b32d99868ff9368306d79cb13c8c092ef712781bb74228a3"
DRAFT_HASH = "b56f6214f0538a8a6218810d5447ccb2a75664a3f4ed9bb62cf73be55dcef390"
RESULT_HASH = "5df6853abef9d4234c31cb39c85a4fe5428b651ef76a28b466bf9cfe58dc5ec4"


def reference():
    # The previous weak-answer screen only considered passages <=850 characters.
    raw = (ROOT/"train-v2.0.json").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=fresh933.SHA:
        raise ValueError("Changed reference source")
    for doc in sorted(json.loads(raw)["data"],key=lambda r:digest(r["title"])):
        for p in doc["paragraphs"]:
            t = p["context"]
            if not 850<len(t)<=1800:
                continue
            for q in sorted(p["qas"],key=lambda r:digest(r["id"])):
                if len(q["question"])<=800 and all(a["text"] in t for a in q["answers"]):
                    yield q,t,doc["title"].replace("_"," ")


def narrative(titles,queries,docs):
    # The test-plot study excluded long documents. Exclude whole shorter
    # sources and both other archives, even when no question was selected.
    pool = []
    for split in ("dev","train","test"):
        for doc in transfer933.corpus(split):
            if split=="test" and len(doc["plot"])>1800:
                end = doc["plot"].rfind(". ",0,1800)
                if end>=1200:
                    pool.append(dict(doc,plot=doc["plot"][:end+1]))
            else:
                titles.add(key(doc["title"]))
                queries.update(key(q["question"]) for q in doc["qa"])
    return disjoint933.select(sorted(pool,key=lambda r:digest(r["id"])),titles,queries,docs)


def sample():
    seen_titles,queries,docs = disjoint933.exclusions()
    previous = [r for split in fresh933.splits().values() for rows in split.values() for r in rows]
    for domain in ("reference","narrative"):
        previous.extend(weak933.screened(domain)[0])
    science = support933.science(200+SIZE)
    if digest(json.dumps(science[:200],sort_keys=True))!=support933.SCIENCE_MANIFEST:
        raise ValueError("Changed prior science manifest")
    previous.extend(science)
    seen_titles.update(key(t) for _,_,t in previous)
    queries.update(key(q["question"]) for q,_,_ in previous)
    passages = {key(t) for _,t,_ in previous}
    plots = {key(d["title"]) for split in ("dev","train","test") for d in transfer933.corpus(split)}
    groups = {}
    for domain,source in (("reference",reference()),
                          ("narrative",narrative(seen_titles.copy(),queries.copy(),docs.copy()))):
        rows = groups[domain] = []
        counts = [0,0]
        for q,t,title in source:
            label = int(not q["answers"])
            if (counts[label]>=SIZE//2 or key(title) in seen_titles or key(t) in passages
                    or key(q["question"]) in queries or domain=="reference" and key(title) in plots
                    or digest(support933.normalized(t)) in docs):
                continue
            rows.append((q,t,title))
            counts[label]+=1
            seen_titles.add(key(title))
            queries.add(key(q["question"]))
            passages.add(key(t))
            if len(rows)==SIZE:
                break
        if len(rows)!=SIZE:
            raise ValueError(f"Insufficient reserved {domain} documents: {counts}")
    groups["science"] = science[200:]
    return groups


def fingerprint(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def snapshots():
    results = blend933.checked(RESULTS,RESULT_HASH)
    if set(results)!={"reference","narrative","science"}:
        raise ValueError("Missing reserved source")
    seen = set()
    for rows,evidence in results.values():
        ids = [r["id"] for r in rows[0]]
        if (len(rows)!=3 or len(ids)!=SIZE or len(set(ids))!=SIZE or seen.intersection(ids)
                or not set(evidence).issubset(ids)
                or any(ids!=[r["id"] for r in batch] for batch in rows[1:])):
            raise ValueError("Unpaired reserved data")
        seen.update(ids)
    return results


def paired(groups,cases):
    drafts = blend933.checked(DRAFTS,DRAFT_HASH)["drafts"]
    if list(drafts)!=[q["id"] for q,_,_ in cases]:
        raise ValueError("Unpaired drafts")
    v,predict = weak933.engine()
    results = {}
    for domain,items in groups.items():
        rows = [[],[],[]]
        evidence = {}
        for q,t,title in items:
            k,question = q["id"],q["question"]
            draft = drafts[k]
            if draft not in t:
                raise ValueError("Untraced draft")
            a,b = v.span(question,t),v.secondary(question,t)
            gold = {weak933.norm(x["text"]) for x in q["answers"]}
            for batch,trial in zip(rows,(guard933,fallback933,draftgate933),strict=True):
                r = predict(question,t,title,a,b,draft,trial)
                answer,p = r["answer"],r["confidence"]
                if answer not in t:
                    raise ValueError("Untraced answer")
                if trial is fallback933 and answer and draft and p<.9:
                    x = support933.signals(v,question,t,draft,a,b,r)
                    evidence[k] = dict(answer=digest(answer),p=p,x=x)
                batch.append(dict(id=k,answer=digest(answer) if answer else "",confidence=p,
                                  exact=int(bool(answer) and weak933.norm(answer) in gold),
                                  attempted=bool(answer and gold),refusal=not answer and not gold))
        results[domain] = [rows,evidence]
        print(domain,len(items),flush=True)
    with RESULTS.open("x") as out:
        json.dump(results,out,allow_nan=False)
    print("Results",fingerprint(RESULTS))


def checked_sample():
    groups = sample()
    if digest(json.dumps(groups,sort_keys=True))!=SOURCE_HASH:
        raise ValueError("Changed source manifest")
    cases = [row for rows in groups.values() for row in rows]
    if len({q["id"] for q,_,_ in cases})!=len(cases):
        raise ValueError("Duplicate reserved ID")
    if len({key(q["question"]) for q,_,_ in cases})!=len(cases) or len({key(t) for _,t,_ in cases})!=len(cases):
        raise ValueError("Repeated question or passage")
    return groups


if __name__=="__main__":
    groups = checked_sample()
    cases = [row for rows in groups.values() for row in rows]
    if sys.argv[1:]==["collect"]:
        reference933.collect_drafts(cases,DRAFTS)
        print("Drafts",fingerprint(DRAFTS))
    elif sys.argv[1:]==["paired"]:
        paired(groups,cases)
    else:
        sys.exit("Expected collect or paired")
