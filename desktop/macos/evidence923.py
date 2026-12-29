"""Strict 2.2 decisions. Only literal spans can leave this module as answers."""
import math
import re
from arbitrate import options, words, choose
from fit923 import apply

def sci_features(scores, claim, proof):
    def polarity(t):
        return bool(words(t) & {"not","no","never","without","neither","cannot","fails","lack"})
    def direction(t):
        return sum(1 if w.startswith(("increas","higher","promot","enhanc","more")) else
                   -1 if w.startswith(("decreas","lower","inhibit","reduc","less")) else 0 for w in words(t))
    return [1, math.log(scores["entailment"]+1e-8), math.log(scores["contradiction"]+1e-8),
            scores["neutral"],int(polarity(claim)!=polarity(proof)),int(direction(claim)*direction(proof)<0),
            len(words(claim)&words(proof))/max(1,len(words(claim)))]

def scientific(v, claim, evidence, weights):
    raw = v.nli(evidence,claim)
    x = sci_features(raw,claim,evidence)
    if x[-1]<.18 or not claim.strip():
        return dict(entailment=0,contradiction=0,neutral=1)
    z = sum(a*b for a,b in zip(weights,x,strict=True))
    support = 1/(1+math.exp(-z))
    # Binary training labels assume relevant evidence. Preserve uncertainty.
    unknown = min(.95,raw["neutral"] * max(0,1-x[-1]))
    return dict(entailment=support*(1-unknown),contradiction=(1-support)*(1-unknown),neutral=unknown)

def resolve(v,query,texts,proposal,policy,cal,rows=None):
    if rows is None:
        rows=options(v,query,texts,proposal)
    fallback=choose(rows,policy)
    if not rows:
        return dict(fallback,category="Insufficient")
    for row in rows:
        text=texts[row["index"]]
        sentence=max((s for s in re.split(r"(?<=[.!?])\s+",text) if row["span"] in s),
                     key=lambda s:len(words(s)&words(query)),default=text)
        agreement=row["generated"] and row["extracted"]
        retry=False
        if proposal and not agreement and sentence!=text:
            other=v.span(query,sentence)
            retry=other["span"].casefold()==row["span"].casefold() and other["margin"]>=2
        if sentence!=text and (row["contradiction"]>.4 or not agreement):
            row.update(v.nli(sentence,f'The answer to "{query}" is {row["span"]}.'))
        row["confidence"]=apply(cal["accuracy"],row["confidence"])
        row["answerability"]=apply(cal["answerable"],1/(1+math.exp(-max(-50,row["margin"])/3)))
        row["relevance"]=apply(cal["relevance"],len(words(query)&words(text))/max(1,len(words(query))))
        row["support"]=apply(cal["entailment"],row["entailment"])
        row["opposition"]=apply(cal["contradiction"],row["contradiction"])
        conflict=row["conflict"]
        if conflict=="Contradictory evidence":
            conflict=""
        if row["contradiction"]>.92 and row["opposition"]>.7 and not (retry or agreement):
            conflict="Strong contradiction in the answer sentence"
        if conflict=="Possible negation conflict" and "not" not in words(query) and (agreement or retry):
            conflict=""
        row["conflict"]=conflict
        row["score"]=.65*row["confidence"]+.25*row["answerability"]+.1*row["relevance"]+.06*retry-.012*row["index"]
        row["retry"]=retry
    eligible=[r for r in rows if not r["conflict"]]
    best=max(eligible or rows,key=lambda r:r["score"])
    def decision(category,reason,accepted=False,alternatives=None):
        return dict(best,category=category,reason=reason,answer=best["span"] if accepted else "",
                    alternatives=alternatives or [])
    if not eligible:
        reason=best["conflict"]
        return decision("Contradicted" if reason.startswith(("Strong","Reversed")) else "Insufficient",reason)
    if best["answerability"]<.45 or best["score"]<.46 or best["margin"]<1:
        return decision("Insufficient","Weak evidence for an answer")
    different=[r for r in eligible if r["span"].casefold()!=best["span"].casefold()
               and r["score"]>=best["score"]-.035 and r["score"]>=.46
               and r["span"].casefold() not in best["span"].casefold()
               and best["span"].casefold() not in r["span"].casefold()]
    if different:
        return decision("Ambiguous","Competing passages",alternatives=[
            dict(index=r["index"],span=r["span"]) for r in [best,different[0]]])
    corroborated=len({r["index"] for r in eligible if r["span"].casefold()==best["span"].casefold()
                      and r["score"]>=.46})>1
    if best["confidence"]>=.8 and (corroborated or best["retry"] or (best["extracted"] and best["generated"])):
        return decision("Verified","Corroborated exact span",True)
    return decision("Supported","Literal excerpt; verify interpretation",True)
