"""Strict 2.4. A correction quotes evidence; it never edits the question into an answer."""
import re
from arbitrate import words, premise
from precision924 import normalize, screen, calibrated, decide924
from evidence923 import scientific

relation = re.compile(r"\b([A-Z][a-z]+) ([a-z]+ed) ([A-Z][a-z]+)\b")
def preflight(q,t):
    reason = screen(q,t)
    if reason: return reason
    for name in re.findall(r"(?i:\baccording to|\battributed to|\bwritten by)\s+([A-Z][a-z]+)",q):
        if name.casefold() not in words(t): return "Missing attribution"
    if words(q) & {"caused","proves","prevented","guaranteed"} and re.search(
            r"\b(?:no causal|cannot establish|does not imply|not caused)\b",t,re.I):
        return "Unsupported causal premise"
    for a,b,c in relation.findall(q):
        if re.search(rf"\b{a} (?:never|did not) {b[:-2]}(?:e)? {c}\b",t):
            return "Denied relationship"
    return ""

def typed(q,span):
    q=q.lower().strip()
    if q.startswith(("how many","how much","what year","what percentage","what proportion")):
        return bool(re.search(r"\d|\b(?:none|zero|one|two|three|four|five|six|seven|eight|nine|ten|half|million|billion)\b",span,re.I))
    if q.startswith("who "): return any(c.isalpha() for c in span)
    return True

def corrected(q,texts,books):
    if not books or len(books)!=len(texts): return
    for a,v,b in relation.findall(q):
        if a==b or any(re.search(rf"\b{a} {v} {b}\b",t) for t in texts): continue
        phrase=f"{b} {v} {a}"
        hits={}
        for i,t in enumerate(texts):
            # Require affirmative assertions, not a substring of a denial or a question.
            for sentence in re.split(r"(?<=[.!?])\s+",t.strip()):
                if re.fullmatch(re.escape(phrase)+r"(?: in \d{4})?\.",sentence):
                    hits.setdefault(books[i],(i,sentence))
        if len(hits)>1:
            (i,s),(j,u)=list(hits.values())[:2]
            if normalize(texts[i])==normalize(texts[j]): continue
            return dict(index=i,second=j,category="Corrected",span=phrase,answer=phrase,
                        reason="Two sources report the reverse relationship",margin=0,
                        confidence=0,entailment=0,neutral=1,contradiction=0)

def decide925(v,q,texts,proposal,policy,cal,profile,fit,raw=None,books=None):
    correction=corrected(q,texts,books)
    if correction: return correction
    reasons=[preflight(q,t) for t in texts]
    valid=[i for i,r in enumerate(reasons) if not r]
    if not valid:
        return dict(index=0,category="Contradicted" if "Reversed relationship" in reasons else "Insufficient",
                    span="",answer="",reason=next(iter(reasons),"No evidence"),confidence=0,
                    margin=-1000,entailment=0,neutral=1,contradiction=0)
    eligible=[texts[i] for i in valid]
    d=decide924(v,q,eligible,proposal,policy,cal,profile,raw)
    d["index"]=valid[d["index"]]
    for alt in d.get("alternatives") or []: alt["index"]=valid[alt["index"]]
    text=texts[d["index"]]
    top=v.span(q,text)
    answer=top["span"]
    if d["answer"] and not typed(q,d["answer"]):
        d.update(answer="",category="Insufficient",reason="Answer type mismatch")
    if not d["answer"] and d["category"]=="Insufficient" and answer and typed(q,answer) and top["margin"]>=3:
        sentences=[s for s in re.split(r"(?<=[.!?])\s+",text) if answer in s]
        if sentences and not premise(q,text,answer):
            unit=max(sentences,key=lambda s:len(words(s)&words(q)))
            retry=v.span(q,unit)
            if retry["span"]==answer and retry["margin"]>=3 and not preflight(q,unit):
                scores=v.nli(unit,f'The answer to "{q}" is {answer}.')
                if scores["contradiction"]<.35 and (unit!=text or normalize(proposal)==normalize(answer)):
                    d.update(answer=answer,span=answer,category="Supported",reason="Sentence reader confirmed passage span",
                             margin=top["margin"],confidence=min(.75,d["confidence"]),generated=answer==proposal,
                             extracted=True,**scores)
    if d["answer"]:
        # Only shorten when both readers propose equivalent literal forms.
        choices=[s for s in top.get("alternatives",[]) if normalize(s)==normalize(d["answer"]) and s in d["answer"]]
        if choices:
            d["span"]=d["answer"]=min(choices+[d["answer"]],key=len)
        d["confidence"]=calibrated(d["confidence"],fit)
    return d

def classify(v,claim,proof,weights):
    result=scientific(v,claim,proof,weights)
    terms=words(claim)-set("a an of the is and in to for on are".split())
    if not terms: return result
    lines=re.split(r"(?<=[.!?])\s+",proof)
    line=max(lines,key=lambda s:len(terms&words(s)))
    overlap=len(terms&words(line))/len(terms)
    if overlap<.35 or result["neutral"]==1: return result
    # A shared topic is not sufficient. Preserve neutral mass for partial matches.
    support=result["entailment"]/(1-result["neutral"])
    neutral=result["neutral"]*(1-overlap)
    return dict(entailment=support*(1-neutral),neutral=neutral,contradiction=(1-support)*(1-neutral))
