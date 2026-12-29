"""Offline source-intervention evidence. Never feed edited text into answer selection."""
import json
import math
import re
import sys

import blend933
import calibrate933 as prior
import interval933
import reserve933
import support933
import weak933
from fresh933 import ROOT,digest
from precision927 import evidence_unit
from score928 import norm

SOURCE_HASH = "be51ea67dc4ccc5ad09c0e3db7161377c60cbb5434c3c3bf5be0b134a82d4843"
DRAFTS = ROOT/"counter-drafts.json"
DRAFT_HASH = "20da2de07249a82cf99e9e8d5858fabff0efb877786b56a11cfebf782a588dc5"
RESULTS = ROOT/"counter-results.json"
RESULT_HASH = "c8abc03306fdd63c7a4da825283fc6a0636cc22d6e20c48f65eb0a967e6981ea"


def snapshots():
    return reserve933.snapshots(RESULTS,RESULT_HASH,size=64,reference_size=40)


def independent():
    groups = reserve933.sample(prior=reserve933.checked_sample(),size=64,reference_counts=(32,8))
    if digest(json.dumps(groups,sort_keys=True))!=SOURCE_HASH:
        raise ValueError("Changed independent manifest")
    items = [item for rows in groups.values() for item in rows]
    for values in ([q["id"] for q,_,_ in items],
                   [reserve933.key(q["question"]) for q,_,_ in items],
                   [reserve933.key(t) for _,t,_ in items]):
        if len(set(values))!=168:
            raise ValueError("Repeated independent question or passage")
    return groups,items


def intervention(q,text,answer):
    # Unique whole spans only. A partial word or repeated answer would
    # leave the location of the intervention ambiguous.
    if not norm(answer) or text.casefold().count(answer.casefold())!=1:
        return None
    match = re.search(r"(?<!\w)"+re.escape(answer)+r"(?!\w)",text)
    if not match or norm(answer) in ("yes","no"):
        return None
    sentence,_ = evidence_unit(q,text,answer)
    if any(c.isdigit() for c in answer):
        # Leave units, separators and signs alone.
        standin = re.sub("[0-9]",lambda m:str(1+int(m[0])%9),answer)
    else:
        standin = "Cedar" if answer[0].isupper() else "marble"
    if standin.casefold() in (text+" "+q).casefold():
        return None
    changed = text[:match.start()]+standin+text[match.end():]
    rest = text.replace(sentence,"",1).strip()
    return standin,changed,rest


def probe(v,q,text,answer):
    edited = intervention(q,text,answer)
    if not edited:
        return None
    target,changed,rest = edited
    results = []
    for reader in (v.span,v.secondary):
        r = reader(q,changed)
        removed = reader(q,rest)["margin"] if rest else None
        if not math.isfinite(r["margin"]) or removed is not None and not math.isfinite(removed):
            raise ValueError("Invalid intervention margin")
        results.append(dict(followed=r["span"]==target and r["margin"]>0,
                            margin=r["margin"],removed=removed))
    return results


def inputs(name):
    if name in prior.PINS:
        rows = prior.cache(name)
        for k,q,t,title,draft,a,b,_,_ in support933.frozen(name):
            if k in rows:
                yield k,q,t,title,draft,a,b,rows.pop(k)
        if rows:
            raise ValueError("Unmatched historical answer")
        return
    if name=="science":
        cases = support933.science()
        drafts = blend933.checked(ROOT/"support-science.json",
            "4721ebacab564dc1654228116ae63dc07dbc97549288488b83366589d66ea3e6")["drafts"]
        _,rows = prior.science_results()
    elif name=="reserve":
        cases = [item for group in reserve933.checked_sample().values() for item in group]
        drafts = blend933.checked(reserve933.DRAFTS,reserve933.DRAFT_HASH)["drafts"]
        rows = {k:r for _,batch in reserve933.snapshots().values() for k,r in batch.items()}
    elif name=="independent":
        _,cases = independent()
        drafts = blend933.checked(DRAFTS,DRAFT_HASH)["drafts"]
        rows = {k:r for _,batch in snapshots().values() for k,r in batch.items()}
    else:
        raise ValueError("Unknown source")
    for item,t,title in cases:
        k = item["id"]
        if k in rows:
            yield k,item["question"],t,title,drafts[k],None,None,rows.pop(k)
    if rows:
        raise ValueError("Unmatched generator answers")


def path(name):
    return ROOT/f"counter-{name}.json"


def collect(names):
    v,predict = weak933.engine()
    for name in names:
        if name not in (*prior.PINS,"science","reserve","independent"):
            raise ValueError("Unknown intervention source")
        target = path(name)
        if target.exists():
            raise FileExistsError(target)
        records = {}
        for k,q,t,title,draft,a,b,row in inputs(name):
            a,b = a or v.span(q,t),b or v.secondary(q,t)
            d = predict(q,t,title,a,b,draft,interval933)
            answer = d["answer"]
            if k in records or not answer or answer not in t or digest(answer)!=row["answer"]:
                raise ValueError("Changed selected answer")
            records[k] = dict(answer=row["answer"],p=d["confidence"],test=probe(v,q,t,answer))
            if len(records)%100==0:
                print(name,len(records),flush=True)
        with target.open("x") as out:
            json.dump(records,out,allow_nan=False)
        print(name,len(records),reserve933.fingerprint(target),flush=True)


if __name__=="__main__":
    if sys.argv[1:]==["drafts"]:
        _,items = independent()
        reserve933.reference933.collect_drafts(items,DRAFTS)
        print(reserve933.fingerprint(DRAFTS))
    elif sys.argv[1:]==["paired"]:
        groups,items = independent()
        reserve933.paired(groups,items,source=DRAFTS,pin=DRAFT_HASH,target=RESULTS)
    else:
        collect(sys.argv[1:])
