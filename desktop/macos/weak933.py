"""Mine uncertain reader forecasts without consulting answer correctness."""
import hashlib
import json
import sys

import fresh933 as source
import guard933
import fallback933
import benchmark927
from fresh933 import ROOT,digest
from disjoint933 import key
from score928 import Verifier,decide928,load,norm
from reference933 import collect_drafts

PINS = {
    "reference":("ae7f3da0ad8dcfe11065b3ad8a17b46f82ffced50db1bac6b98b47c1970ab6e3",
                 "7e54251e1ce8edd22f9ec8a0b3a01a4eb233177d3ec78a4c938837a4c2644aba",
                 "83d518bdd8aa9d0a26c1b233bef47af95bc2567aad068effd4130f297560b180"),
    "narrative":("dbd7a7701fb46f0b9c0d2dc6001492515da60d6658372e6d198db38cc206bf80",
                 "dd6aa3adffe53ebc363e3201593f1d72b5300701fb61e444b56350a8827eba91",
                 "1cb440767b33e21fcef83cf37d559569ef6f33c9df569866172527020f3910b3"),
}


def pool(domain):
    previous = [r for group in source.splits().values() for rows in group.values() for r in rows]
    titles,queries,docs = source.data.exclusions()
    titles.update(key(t) for _,_,t in previous)
    queries.update(key(q["question"]) for q,_,_ in previous)
    passages = {key(t) for _,t,_ in previous}
    if domain=="narrative":
        for q,t,title in source.cases("unused"):
            if key(title) not in titles and key(q["question"]) not in queries and key(t) not in passages:
                yield q,t,title
        return
    titles.update(key(d["title"]) for split in ("train","dev","test") for d in source.corpus(split))
    raw = (ROOT/"train-v2.0.json").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=source.SHA:
        raise ValueError("Unexpected SQuAD source")
    articles = sorted(json.loads(raw)["data"],key=lambda a:digest(a["title"]))
    for article in articles:
        title = article["title"].replace("_"," ")
        if key(title) in titles:
            continue
        titles.add(key(title))
        pages = sorted(article["paragraphs"],key=lambda p:digest(p["context"]))
        count = 0
        for page in pages:
            t = page["context"]
            if (len(t)>850 or key(t) in passages or
                    digest(benchmark927.normalized(t)) in docs):
                continue
            for q in sorted(page["qas"],key=lambda q:digest(q["id"])):
                query = key(q["question"])
                if query in queries or len(q["question"])>800:
                    continue
                queries.add(query)
                passages.add(key(t))
                yield q,t,title
                count+=1
                break
            if count>=10:
                break


def engine():
    v = Verifier(".build/922/proModels",".build/ranker92")
    v.models["secondary"] = Verifier(".build/921").models["qa"]
    fit,gate,profiles = map(load,["confidence927-pro.json","verifier928-pro.json","span933-pro.json"])

    def forecast(q,text,title,a,b,proposal,trial):
        return decide928(v,q,[text],proposal,fit,gate,reader=a,second=b,profiles=profiles,
                         strict29=True,strict30=True,trial=trial,source_title=title)
    return v,forecast


def screen(domain):
    v,forecast = engine()
    hits = i = 0
    out = ROOT/f"weak-screen-{domain}.jsonl"
    with out.open("x") as f:
        for i,(item,text,title) in enumerate(pool(domain),1):
            if i%100==0:
                print(domain,i,hits,flush=True)
            q = item["question"]
            a = v.span(q,text)
            if a["margin"]<=0 or not norm(a["span"]):
                continue
            b = v.secondary(q,text)
            for draft in dict.fromkeys([a["span"],b["span"]]):
                if not draft:
                    continue
                g = forecast(q,text,title,a,b,draft,guard933)
                if not g["answer"] or g["confidence"]>=.7:
                    continue
                d = forecast(q,text,title,a,b,draft,fallback933)
                if d["answer"]==g["answer"] and d["confidence"]>g["confidence"]:
                    print(json.dumps([item["id"],a,b]),file=f,flush=True)
                    hits+=1
                    break
        print("complete",domain,i,hits,flush=True)


def partition(cases):
    # Partition whole documents using only title hashes, never the labels.
    titles = sorted({key(t) for q,text,t in cases},key=digest)
    reserved = set(titles[::3])
    return {name:[row for row in cases if (key(row[2]) in reserved)==held]
            for name,held in (("development",False),("validation",True))}


def screened(domain):
    path = ROOT/f"weak-screen-{domain}.jsonl"
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=PINS[domain][0]:
        raise ValueError("Changed or incomplete screen")
    predictions = {}
    for line in raw.splitlines():
        k,a,b = json.loads(line)
        if k in predictions:
            raise ValueError("Duplicate screening row")
        predictions[k] = (a,b)
    rows = [row for row in pool(domain) if row[0]["id"] in predictions]
    if [q["id"] for q,t,title in rows]!=list(predictions):
        raise ValueError("Screen changed order or source")
    for q,text,title in rows:
        if any(reader["span"] not in text for reader in predictions[q["id"]]):
            raise ValueError("Untraced prediction")
    if digest(json.dumps(rows,sort_keys=True))!=PINS[domain][1]:
        raise ValueError("Changed source")
    return rows,predictions


def collect(domain):
    rows,_ = screened(domain)
    collect_drafts(rows,ROOT/f"weak-drafts-{domain}.json")


def evaluate(domain):
    rows,predictions = screened(domain)
    raw = (ROOT/f"weak-drafts-{domain}.json").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=PINS[domain][2]:
        raise ValueError("Changed generator drafts")
    drafts = json.loads(raw)["drafts"]
    if list(drafts)!=list(predictions):
        raise ValueError("Unpaired drafts")
    _,forecast = engine()
    for name,items in partition(rows).items():
        results = [[],[]]
        for item,text,title in items:
            k = item["id"]
            a,b = predictions[k]
            draft = drafts[k]
            if draft not in text:
                raise ValueError("Untraced draft")
            gold = {norm(x["text"]) for x in item["answers"]}
            for batch,trial in zip(results,(guard933,fallback933),strict=True):
                d = forecast(item["question"],text,title,a,b,draft,trial)
                answer = d["answer"]
                if answer and answer not in text:
                    raise ValueError("Untraced answer")
                batch.append(dict(id=k,answer=digest(answer) if answer else "",
                                  document=digest(key(title)),confidence=d["confidence"],
                                  exact=int(bool(answer) and norm(answer) in gold),
                                  attempted=bool(answer and gold),refusal=not answer and not gold))
        out = ROOT/f"weak-{domain}-{name}.json"
        with out.open("x") as f:
            json.dump(results,f,allow_nan=False)
        print(name,len(items),hashlib.sha256(out.read_bytes()).hexdigest(),flush=True)


if __name__=="__main__":
    if sys.argv[1] not in ("reference","narrative"):
        raise ValueError("Expected reference or narrative")
    action = {"screen":screen,"collect":collect,"evaluate":evaluate}
    action[sys.argv[2] if len(sys.argv)>2 else "screen"](sys.argv[1])
