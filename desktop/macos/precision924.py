"""Premise screening and sentence/paragraph consensus for literal answers."""
import math
import re
from collections import defaultdict
from arbitrate import words,options
from evidence923 import resolve
from fit923 import apply

def normalize(s):
    return " ".join(re.sub(r"(?<=\d),(?=\d{3}\b)","",s.casefold()).replace("percent","%")
                    .replace(" %","%").strip(" \t\n.,;:").split())

def screen(query,text):
    q,t=words(query),words(text)
    quantity=r"(?<!\w)\d+(?:[.,]\d+)*(?:\s*(?:mg|kg|km|ml|cm|mm|g|m|%)(?!\w))?"
    numbers=lambda s: {x.replace(" ","") for x in re.findall(quantity,normalize(s))}
    if numbers(query)-numbers(text):
        return "Date, quantity or unit not confirmed"
    if (q & {"all","always","everyone","never","every"}) - t:
        return "Scope exceeds the evidence"
    for who in re.findall(r"\b(?:according to|by|attributed to)\s+([A-Z][a-z]+)",query,flags=0):
        if who.casefold() not in t:
            return "Attribution not supported"
    for a,verb,b in re.findall(r"\b([A-Z]\w+)\s+(\w+ed)\s+([A-Z]\w+)",query):
        if re.search(rf"\b{b}\s+{verb}\s+{a}\b",text):
            return "Reversed relationship"
    if q & {"not","without","neither"} and not t & {"not","no","without","neither","never"}:
        return "Negated premise not supported"
    if not t & {"causes","caused","causal","causation"} and q & {"caused","causes","proves"} and t & {"correlation","association","observational"}:
        return "Association does not establish causation"
    for name in re.findall(r"(?<=\s)[A-Z][a-z]+(?:\s+[A-Z][a-z]+)+",query):
        if not words(name)<=t:
            return "Named entity not confirmed"
    return ""

def calibrated(x,profile):
    if "beta" not in profile: return apply(profile["curve"],x)
    a,b,c=profile["beta"]
    z=a*math.log(max(x,1e-6))-b*math.log(max(1-x,1e-6))+c
    return 1/(1+math.exp(-max(-50,min(50,z))))

def decide924(v,query,texts,proposal,policy,cal,profile,raw=None):
    reasons=[screen(query,t) for t in texts]
    rows=[]
    for i,text in enumerate(texts):
        if reasons[i]: continue
        candidates=raw if raw is not None and len(texts)==1 else options(v,query,[text],proposal)
        spans=v.span(query,text)
        # Retain the original source string even when normalized forms agree.
        for row in candidates:
            row=dict(row,index=i,features=list(row["features"]))
            if normalize(row["span"])==normalize(proposal) and proposal:
                row["generated"]=True
                row["features"][2]=1
                row["features"][4]=int(row["extracted"])
            if not row["extracted"] and any(normalize(a)==normalize(row["span"]) for a in spans.get("alternatives",[])):
                row["features"][3]=1
            rows.append(row)
    if not rows:
        why=next((x for x in reasons if x),"No literal answer found")
        return dict(category="Contradicted" if why=="Reversed relationship" else "Insufficient",
                    answer="",span="",index=0,reason=why,margin=-1000,confidence=0,
                    entailment=0,neutral=1,contradiction=0)
    result=resolve(v,query,texts,proposal,policy,cal,rows)
    votes=defaultdict(dict)
    for row in rows:
        if row["conflict"] or row["margin"]<1 or row["score"]<.46: continue
        key=normalize(row["span"])
        source=normalize(texts[row["index"]])
        votes[key][source]=max(votes[key].get(source,0),row["score"])
    if votes:
        ranking=sorted(((sum(hits.values()),key) for key,hits in votes.items()),reverse=True)
        weight,winner=ranking[0]
        if len(votes[winner])>=2 and (len(ranking)==1 or weight>ranking[1][0]+.12):
            best=max((r for r in rows if not r["conflict"] and normalize(r["span"])==winner and r["margin"]>=1),key=lambda r:r["score"])
            result=dict(best,answer=best["span"],category="Verified",reason="Matching excerpts in distinct passages")
    result["confidence"]=calibrated(result["confidence"],profile)
    if result["answer"] and result["confidence"]<.45:
        result.update(answer="",category="Insufficient",reason="Low calibrated precision")
    return result
