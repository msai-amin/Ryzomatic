"""Scientific evidence is classified separately from literal QA."""
import math
import re
from arbitrate import words
from science926 import signals as base, SKIP, direction, NEG

NUM = r"[+\-−]?(?:\d+(?:\.\d+)?|\.\d+)(?:[eE][+\-−]?\d+)?"
CUES = [
    (r"\bp[ -]?value\b",rf"\bp(?:[ -]?value)?\s*(?:was|of|=|:)\s*({NUM})"),
    (r"\b(?:sample size|how many (?:subjects|participants|patients))\b",
     r"\b(?:n\s*[:=]\s*|enrolled\s+|sample size (?:was|of) )(\d+(?:,\d{3})*)\b"),
    (r"\b(?:confidence interval|CI)\b",rf"\b(?:confidence interval|CI)\s*(?:was|of|[:=])?\s*[\[(]?({NUM}\s*(?:to|,|–)\s*{NUM})"),
    (r"\b(?:odds ratio|OR)\b",rf"\b(?:odds ratio|OR)\s*(?:was|of|=|:)\s*({NUM})"),
    (r"\b(?:hazard ratio|HR)\b",rf"\b(?:hazard ratio|HR)\s*(?:was|of|=|:)\s*({NUM})"),
    (r"\b(?:relative risk|risk ratio|RR)\b",rf"\b(?:relative risk|risk ratio|RR)\s*(?:was|of|=|:)\s*({NUM})"),
]

def statistic(q, text):
    """Only explicit equalities, not significance inferred from a bound."""
    for cue, pattern in CUES:
        if not re.search(cue, q.replace(" or "," "), re.I): continue
        values = {m[1] for m in re.finditer(pattern, text, re.I)}
        if len(values) == 1: return values.pop(), ""
        if values: return "", "Conflicting statistical estimates"
        if "value" in cue and re.search(r"\bp\s*[<>≤≥]",text,re.I):
            return "", "Only a bound is reported"
    return "", ""

def scope(q, proof):
    terms, evidence = words(q), words(proof)
    if terms & {"proved","causes","caused","prevents","prevented","proves","causal"}:
        if evidence & {"correlational","observational","correlation","correlated","association","survey"}:
            return "Association is not a causal result"
    if terms & {"significant","significantly"} and not terms & NEG and re.search(
        r"\b(?:not (?:statistically )?significant|non[- ]?significant|failed to reach significance)\b", proof, re.I):
        return "Significance not established"
    for group in ("infants children adolescents adults","female male","patients controls","humans mice rats"):
        categories=set(group.split())
        if terms & categories and evidence & categories and (terms & categories)-evidence:
            return "Study population mismatch"
    return ""

def signals(v,claim,proof):
    x=base(v,claim,proof)
    q=words(claim)-SKIP
    lines=re.split(r"(?<=[.!?])\s+",proof)
    best=max(range(len(lines)),key=lambda i: len(q & words(lines[i])))
    sentence=lines[best]
    context=" ".join(lines[max(0,best-1):best+2])
    for part in (sentence,context):
        pair=v.nli(part,claim)
        x += [pair["entailment"],pair["contradiction"],pair["neutral"]]
    def stems(a): return {w[:5] for w in a if len(w)>=4}
    match=stems(q)
    tokens=words(proof)-SKIP
    contrast=bool(words(sentence)&NEG) != bool(q&NEG)
    x += [len(match & stems(tokens))/max(1,len(match)),
          direction(q)*direction(tokens),int(contrast and len(q&tokens)>=3),
          bool(scope(claim,proof)),bool(re.search(r"\b(?:no effect|not associated|did not|failed to)\b",sentence,re.I))]
    return x

def classify(v,claim,proof,model):
    x=signals(v,claim,proof)
    def probability(weights):
        z=sum(a*b for a,b in zip(weights,x,strict=True))
        return 1/(1+math.exp(-max(-40,min(40,z))))
    related=probability(model["related"])
    support=probability(model["support"])
    if not claim.strip() or not proof.strip() or (x[4]<.15 and x[20]<.25):
        related=0
    if scope(claim,proof) and support>.5:
        related=min(.4,related)
    return dict(entailment=support*related,neutral=1-related,contradiction=(1-support)*related)
