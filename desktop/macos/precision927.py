"""Strict Academic Mode 2.6: premise, literal extraction, evidence and calibration."""
import re
from collections import defaultdict
from arbitrate import words
from precision925 import typed
from precision926 import preflight as screen, correction, candidates, predict, refusal, norm, STOP
from precision924 import calibrated
from science927 import scope, statistic

NEG = {"not","no","never","neither","without","except"}
DIRECT = {"Reversed relationship","Denied relationship","Significance not established",
          "Study population mismatch","Conflicting statistical estimates","Unsupported universal premise"}
NUMERIC = re.compile(r"\b(?:how many|how much|year|percentage|percent|odds|ratio|value|interval|sample size|score)\b",re.I)

def preflight(q,text):
    reason=screen(q,text)
    if reason: return reason
    conflict=scope(q,text)
    if conflict: return conflict
    # Active questions and passive forms can encode the same directional premise.
    for pattern in (r"\bdid ([A-Z][a-z]+) (\w+) ([A-Z][a-z]+)\b",
                    r"\b([A-Z][a-z]+) (?:had|has) (\w+ed) ([A-Z][a-z]+)\b"):
        for a,verb,b in re.findall(pattern,q):
            past=verb if verb.endswith("ed") else verb.removesuffix("e")+"ed"
            if re.search(rf"\b{b} {past} {a}\b",text): return "Reversed relationship"
            if re.search(rf"\b{a} (?:never|did not) {verb} {b}\b",text): return "Denied relationship"
    for b,verb,a in re.findall(r"\b([A-Z][a-z]+) was (\w+ed) by ([A-Z][a-z]+)\b",q):
        if re.search(rf"\b{b} {verb} {a}\b",text): return "Reversed relationship"
    return ""

def evidence_unit(q,text,span):
    lines=re.split(r"(?<=[.!?])\s+",text)
    terms=words(q)-STOP
    indices=[i for i,s in enumerate(lines) if span in s]
    if not indices: return text,text
    i=max(indices,key=lambda j:len(words(lines[j]) & terms))
    return lines[i]," ".join(lines[max(0,i-1):i+2])

def domain(q,academic):
    return "science" if academic else "numeric" if NUMERIC.search(q) else "general"

def features(q,text,proposal,reader):
    rows=list(candidates(q,text,proposal,reader))
    top=next((r for r in rows if r["extracted"]),None)
    if not top: return None
    span=top["span"]
    line,_=evidence_unit(q,text,span)
    terms=words(q)-STOP
    overlap=len(terms&words(line))/max(1,len(terms))
    gap=reader["margin"]-reader["margins"][1] if len(reader["margins"])>1 else 0
    return top["features"]+[overlap,min(max(gap,0),10)/5,
             bool(words(line)&NEG)!=bool(words(q)&NEG),
             len(words(span)&terms)/max(1,len(words(span))),bool(NUMERIC.search(q))]

def boundary(q,text,reader,proposal):
    # Do not replace a strong independent reader with a different generator guess.
    span=reader["span"]
    options=[(s,m) for s,m in zip(reader["alternatives"],reader["margins"],strict=True)
             if s and s in text and m>=reader["margin"]-3]
    if not span or span not in text: return "","Missing literal reader span"
    reported,problem=statistic(q,text)
    if problem: return "",problem
    if reported and any(s==reported for s,_ in options):
        return reported,"Unique statistic"
    variants=[s for s,_ in options if norm(s)==norm(span) and s in span]
    if variants: span=min([span]+variants,key=len)
    if not typed(q,span):
        agreed=next((s for s,m in options if m>0 and typed(q,s) and norm(s)==norm(proposal)),None)
        if agreed: return agreed,"Typed alternative confirmed by generator"
        return "","Answer type mismatch"
    # A number inside a longer decimal or a fragment of a name is not a citation.
    if not re.search(r"(?<!\w)"+re.escape(span)+r"(?!\w)",text):
        whole=[s for s,m in options if span in s and re.search(r"(?<!\w)"+re.escape(s)+r"(?!\w)",text)]
        if whole: return min(whole,key=len),"Complete token boundary"
        return "","Truncated word"
    return span,"Reader and generator agree" if norm(span)==norm(proposal) else "Independent reader"

def decide927(v,q,texts,proposal,fit,books=None,digests=None,reader=None,academic=None):
    if not texts or not q.strip(): return refusal("No question or evidence")
    if any(items is not None and len(items)!=len(texts) for items in (books,digests,academic)):
        raise ValueError("Misaligned evidence")
    reasons=[preflight(q,t) for t in texts]
    audit=[f"#{i+1} premise: {r}" for i,r in enumerate(reasons) if r]
    if all(reasons):
        fixed=correction(q,texts,books,digests)
        if fixed: return dict(fixed,audit=audit)
        return refusal(reasons[0],category="Contradicted" if reasons[0] in DIRECT else "Insufficient",audit=audit)
    pool=[]
    conflicts=[]
    for i,t in enumerate(texts):
        if reasons[i]: continue
        pred=reader if reader is not None and len(texts)==1 else v.span(q,t)
        margin=pred["margin"]
        x=features(q,t,proposal,pred)
        if x is None:
            audit.append(f"#{i+1} no literal candidate")
            continue
        key=domain(q,academic and academic[i])
        profile=fit[key]
        p=predict(profile["rank"],x)
        related=predict(profile["answerable"],x)
        span,why=boundary(q,t,pred,proposal)
        audit.append(f"#{i+1} {key}: margin {margin:.2f}, answerability {related:.2f}, {why}")
        if not span:
            if why in DIRECT: conflicts.append(why)
            continue
        agrees=bool(proposal) and norm(span)==norm(proposal)
        if margin<profile["floor"] or (margin<3 and related<profile["minimum"] and not agrees):
            audit.append(f"#{i+1} below {key} evidence threshold")
            continue
        line,context=evidence_unit(q,t,span)
        if scope(q,line) or (words(q)&NEG and not words(line)&NEG):
            conflicts.append("Answer sentence conflicts with the premise")
            audit.append(f"#{i+1} conflicting sentence")
            continue
        # A lone high contradiction score on a quoted question is unreliable.
        # Check the local context before vetoing a plausible reader answer.
        claim=f'The answer to "{q}" is {span}.'
        scores=v.nli(line,claim)
        if scores["contradiction"]>.90:
            second=v.nli(context,claim) if context!=line else None
            explicit=bool(words(line)&NEG) and not bool(words(q)&NEG)
            if explicit or (second and second["contradiction"]>.92 and margin<3 and not agrees):
                conflicts.append("Contradiction confirmed in supporting context")
                audit.append(f"#{i+1} {conflicts[-1]}")
                continue
            audit.append(f"#{i+1} isolated contradiction not confirmed")
        confidence=calibrated(p,profile["calibration"])
        pool.append(dict(index=i,span=span,margin=margin,reason=why,generated=agrees,
                         extracted=span==pred["span"],confidence=confidence,answerability=related,
                         relevance=x[8],support=scores["entailment"],opposition=scores["contradiction"],**scores))
    if not pool:
        return refusal(conflicts[0] if conflicts else "No admissible reader answer",
                       category="Contradicted" if conflicts else "Insufficient",audit=audit)
    groups=defaultdict(list)
    for row in pool: groups[norm(row["span"])].append(row)
    def witness(row):
        if not books or not digests: return
        i=row["index"]
        for other in groups[norm(row["span"])]:
            j=other["index"]
            if (books[i] and books[j] and books[i]!=books[j] and digests[i] and digests[j]
                and digests[i]!=digests[j] and norm(texts[i])!=norm(texts[j])):
                return j
    def priority(r):
        return .6*r["confidence"]+.25*r["answerability"]+.15*r["relevance"]-.015*r["index"]+.05*(witness(r)!=None)
    pool.sort(key=priority,reverse=True)
    best=pool[0]
    key=norm(best["span"])
    rival=next((r for r in pool[1:] if norm(r["span"])!=key and priority(best)-priority(r)<.035),None)
    if rival:
        return dict(refusal("Competing literal answers",best["index"],"Ambiguous",audit),
                    alternatives=[dict(index=r["index"],span=r["span"]) for r in [best,rival]])
    other=witness(best)
    verified=other is not None and best["confidence"]>=.9 and best["entailment"]>=.8
    audit.append(f'#{best["index"]+1} selected: {best["reason"]}')
    return dict(best,answer=best["span"],category="Verified" if verified else "Supported",
                second=other if verified else None,audit=audit)
