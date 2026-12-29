"""Question-disjoint, shared-source Pro reader check. No generator drafts."""
import hashlib
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import candidate933
import scope933
from release933 import ece,brier
from score928 import Verifier,decide928,load,norm


def sample(batch=2):
    prior = {key for n in range(923,927) for key in load(f"questions{n}.json")}
    if len(prior)!=9000:
        raise ValueError("Unexpected prior splits")
    items = [(q,p["context"][:1800],doc["title"].replace("_"," ")) for doc in load(".build/926/data/dev-v2.0.json")["data"]
             for p in doc["paragraphs"] for q in p["qas"]]
    used = {norm(q["question"]) for q,_,_ in items if q["id"] in prior}
    counts = [0,0]
    for q,text,title in sorted(items,key=lambda item: hashlib.sha256(item[0]["id"].encode()).digest()):
        label = int(q["is_impossible"])
        key = norm(q["question"])
        if q["id"] in prior or key in used or counts[label]>=200*(batch+1):
            continue
        if not label and not any(a["text"] in text for a in q["answers"]):
            continue
        used.add(key)
        counts[label]+=1
        if counts[label]>200*batch:
            yield q,text,title
    if counts!=[200*(batch+1)]*2:
        raise ValueError("Incomplete holdout")


def predict(cases,trials,*,drafts=None,narrative=False):
    if narrative:
        if drafts is not None:
            raise ValueError("Narrative profile requires reader-only inference")
        import transfer933
        profile = load(transfer933.FROZEN)
    v = Verifier(".build/922/proModels",".build/ranker92")
    v.models["secondary"] = Verifier(".build/921").models["qa"]
    fit,gate,profiles = map(load,["confidence927-pro.json","verifier928-pro.json","span933-pro.json"])
    results = [[] for _ in trials]
    for i,(q,text,title) in enumerate(sample() if cases is None else cases,1):
        question = q["question"][:800]
        a,b = v.span(question,text),v.secondary(question,text)
        gold = {norm(r["text"]) for r in q["answers"]}
        draft = drafts[q["id"]] if drafts is not None else ""
        unanimous = bool(norm(draft) and norm(a["span"])==norm(b["span"])==norm(draft))
        for rows,trial in zip(results,trials,strict=True):
            d = decide928(v,question,[text],draft,fit,gate,reader=a,second=b,
                          profiles=profiles,strict29=True,strict30=True,trial=trial,source_title=title)
            if narrative and rows is not results[0]:
                d = transfer933.calibrated_result(d,a,b,profile,domain="narrative",
                                                  draft=draft,edition="pro")
            answer = d["answer"]
            if answer and answer not in text:
                raise ValueError("Untraced answer")
            rows.append(dict(id=q["id"],exact=int(bool(answer) and norm(answer) in gold),
                             attempted=bool(answer and gold),refusal=not answer and not gold,
                             confidence=d["confidence"],answer=answer,unanimous=unanimous,
                             document=hashlib.sha256(title.encode()).hexdigest()))
        if i%100==0:
            print(i,flush=True)
    return results


def evaluate(cases=None,trials=(candidate933,scope933),*,drafts=None,narrative=False):
    results = predict(cases,trials,drafts=drafts,narrative=narrative)
    checks = []
    for trial,rows in zip(trials[1:],results[1:],strict=True):
        print(trial.__name__)
        checks.append(compare((results[0],rows)))
    return bool(checks) and all(checks)


def compare(results):
    passed = True
    for name,test in [("exact",lambda r:r["exact"]),("attempts",lambda r:r["attempted"]),
                      ("refusals",lambda r:r["refusal"]),
                      ("high correct",lambda r:r["exact"] and r["confidence"]>=.9)]:
        old,new = [{r["id"] for r in data if test(r)} for data in results]
        print(name,len(old),len(new),"lost",len(old-new))
        passed &= not old-new
    answers = [[r for r in rows if r["answer"]] for rows in results]
    for name,metric in [("ECE",ece),("Brier",brier)]:
        old,new = map(metric,answers)
        print(name,old,new)
        passed &= new<=old
    high = [[r for r in data if r["confidence"]>=.9] for data in answers]
    hits = [sum(r["exact"] for r in data) for data in high]
    print("high precision",[(n,len(data)) for n,data in zip(hits,high)])
    passed &= bool(all(high)) and hits[1]*len(high[0])>=hits[0]*len(high[1])
    shared = [(a,b) for a,b in zip(*results,strict=True) if a["answer"] and b["answer"]]
    if not shared:
        raise ValueError("No shared answers")
    for name,metric in [("shared ECE",ece),("shared Brier",brier)]:
        old,new = map(metric,zip(*shared))
        print(name,len(shared),old,new)
        passed &= new<=old
    print("changed answers",sum(a["answer"]!=b["answer"] for a,b in zip(*results)))
    print("changed forecasts",sum(a["confidence"]!=b["confidence"] for a,b in zip(*results)))
    return passed


if __name__=="__main__":
    sys.exit(0 if evaluate() else 1)
