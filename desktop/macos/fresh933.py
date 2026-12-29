"""Document-separated local draft collection, never used for answer selection."""
import hashlib
import json
import sys

import benchmark927
import disjoint933 as data
from reference933 import ROOT,collect_drafts
from transfer933 import cases,corpus

SOURCE = "https://rajpurkar.github.io/SQuAD-explorer/dataset/train-v2.0.json"
SHA = "68dcfbb971bd3e96d5b46c7177b16c1a4e7d4bdef19fb204502738552dede002"
SIZES = {"reference":(320,128),"narrative":(140,80)}


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()


def reference():
    raw = (ROOT/"train-v2.0.json").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=SHA:
        raise ValueError("Unexpected SQuAD source")
    titles,questions,docs = data.exclusions()
    for article in sorted(json.loads(raw)["data"],key=lambda x:digest(x["title"])):
        title = data.key(article["title"])
        if title in titles:
            continue
        titles.add(title)
        # One question of each class per article, on different passages.
        chosen = {}
        for page in sorted(article["paragraphs"],key=lambda x:digest(x["context"])):
            text = page["context"][:1800]
            fingerprint = benchmark927.digest(benchmark927.normalized(text).encode())
            if fingerprint in docs:
                continue
            for q in sorted(page["qas"],key=lambda x:digest(x["id"])):
                missing = q["is_impossible"]
                key = data.key(q["question"])
                if missing in chosen or not key or key in questions or len(q["question"])>800:
                    continue
                if not missing and not any(a["text"] in text for a in q["answers"]):
                    continue
                chosen[missing] = (q,text,article["title"].replace("_"," "))
                questions.add(key)
                docs.add(fingerprint)
                break
            if len(chosen)==2:
                yield from chosen.values()
                break


def splits():
    groups = {"development":{},"validation":{}}
    seen,queries,passages,ids = set(),set(),set(),set()
    for domain,source in (("reference",reference()),("narrative",cases("unused"))):
        used = set()
        source = iter(source)
        for name,size in zip(groups,SIZES[domain],strict=True):
            rows = groups[name][domain] = []
            for q,text,title in source:
                key,query,passage = map(data.key,(title,q["question"],text))
                if key in seen or query in queries or passage in passages or q["id"] in ids:
                    continue
                rows.append((q,text,title))
                used.add(key)
                queries.add(query)
                ids.add(q["id"])
                if len(rows)==size:
                    break
            if len(rows)!=size:
                raise ValueError("Insufficient independent documents")
            seen.update(used)
            passages.update(data.key(t) for _,t,_ in rows)
    return groups


def target(name):
    return ROOT/f"fresh-{name}.json"


def overlapping_titles():
    # Check the entire plot archives, including documents not sampled.
    titles = {data.key(d["title"]) for split in ("train","dev","test") for d in corpus(split)}
    return {name:{digest(t) for _,_,t in group["reference"] if data.key(t) in titles}
            for name,group in splits().items()}


if __name__=="__main__":
    for name,group in splits().items():
        rows = group["reference"]+group["narrative"]
        print(name,digest(json.dumps(rows,sort_keys=True)),flush=True)
        for domain,items in group.items():
            print(domain,len(items),len({t for _,_,t in items}),sum(bool(q["answers"]) for q,_,_ in items),flush=True)
        if name in sys.argv:
            collect_drafts(rows,target(name))
