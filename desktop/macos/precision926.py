"""Strict 2.5: hard constraints, then one candidate ranker and one answer calibration."""
import math
import re
from collections import defaultdict
from arbitrate import words
from precision925 import preflight as previous, typed
from science926 import statistic, question_type

STOP=set("a an the what which when where why who does do did is was were and of for to in from by at how on are has had with".split())
DIRECTION={"Reversed relationship","Denied relationship"}
POPULATIONS={"adults","children","infants","adolescents","men","women","mice","rats","humans"}
NAMES=re.compile(r"\b[A-Z][a-z]{2,}\b")

def norm(value):
    value=re.sub(r"(?<=\d),(?=\d{3}\b)","",value.casefold())
    return " ".join(value.strip(" .,;:").replace("percent","%").replace(" %","%").split())

def preflight(q,text):
    reason=previous(q,text)
    if reason: return reason
    tokens,context=words(q),words(text)
    if tokens & POPULATIONS and context & POPULATIONS and (tokens & POPULATIONS)-context:
        return "Study population mismatch"
    if tokens & {"proves","caused","causes","prevented"} and context & {"observational","survey","correlated","correlation","association"}:
        return "Unsupported causal interpretation"
    if re.search(r"\b(?:all|every|always)\b",q,re.I) and re.search(r"\b(?:not all|not every|not always)\b",text,re.I):
        return "Unsupported universal premise"
    if re.search(r"\b(?:significant|significantly)\b",q,re.I) and "not" not in tokens and re.search(
            r"\b(?:not (?:statistically )?significant|non-?significant)\b",text,re.I):
        return "Significance not established"
    for name in NAMES.findall(q[1:]):
        if name.lower() not in STOP|{"whose","whom","according","during","under","after","before"}|context:
            return "Named entity not confirmed"
    return ""

def refusal(reason,index=0,category="Insufficient",audit=None):
    return dict(index=index,answer="",span="",reason=reason,category=category,confidence=0,
                margin=-1000,entailment=0,neutral=1,contradiction=0,audit=audit or [])

def correction(q,texts,books,digests):
    if not books or not digests or len(books)!=len(texts) or len(digests)!=len(texts): return
    # Only the directional premise can be corrected. All other qualifiers must hold.
    match=re.fullmatch(r"(?:Is it true that )?([A-Z][a-z]+) ([a-z]+ed) ([A-Z][a-z]+)(?: in (\d{4}))?(?: for what role)?\??",q.strip())
    if not match: return
    a,verb,b,year=match.groups()
    if a==b: return
    reverse=f"{b} {verb} {a}"
    hits=[]
    dates=set()
    for i,t in enumerate(texts):
        if re.search(rf"\b{a} {verb} {b}\b",t): return
        for sentence in re.split(r"(?<=[.!?])\s+",t.strip()):
            if reverse not in sentence: continue
            fact=re.fullmatch(re.escape(reverse)+r"(?: in (\d{4}))?\.",sentence)
            if not fact: return
            date=fact[1]
            if date: dates.add(date)
            if year and date!=year: return
            if preflight(q.replace(match[1]+" "+verb+" "+match[3],reverse),sentence): return
            if books[i] and digests[i]: hits.append(i)
    if len(dates)>1: return
    for i in hits:
        for j in hits:
            if books[i]==books[j] or digests[i]==digests[j] or norm(texts[i])==norm(texts[j]): continue
            answer=reverse+(" in "+year if year else "")
            return dict(refusal("Two distinct documents assert the reverse relationship",i,"Corrected"),
                        second=j,answer=answer,span=answer)

def sigmoid(z):
    return 1/(1+math.exp(-max(-40,min(z,40))))

def predict(weights,x):
    return sigmoid(sum(a*b for a,b in zip(weights,x,strict=True)))

def candidates(q,text,g,reader):
    proposed=g if g and g in text else ""
    spans=list(zip(reader.get("alternatives",[])[:5],reader.get("margins",[])[:5],strict=True))
    if proposed and all(s!=proposed for s,_ in spans):
        spans.append((proposed,min(0,reader["margin"]-6)))
    terms=words(q)-STOP
    overlap=len(terms & words(text))/max(1,len(terms))
    clip=lambda x:max(-4,min(4,x/4))
    top=reader["margin"]
    gap=top-spans[1][1] if len(spans)>1 else 0
    for k,(s,m) in enumerate(spans):
        if not s or s not in text or not any(c.isalnum() for c in s): continue
        gen=bool(proposed) and norm(s)==norm(proposed)
        first=s==reader["span"]
        echoed=norm(s) in norm(q)
        x=[1,clip(top),clip(m),clip(gap),first,gen,gen and first,bool(proposed),
           overlap,echoed,min(len(s.split()),15)/5,typed(q,s),bool(re.search(r"\d",s)),
           bool(s[0].isupper()),s.endswith("."),min(k,5)/5,clip(top)*gen,overlap*gen]
        yield dict(span=s,features=x,margin=m,generated=gen,extracted=first,relevance=overlap)

def ranked(q,text,g,reader,fit):
    for row in candidates(q,text,g,reader):
        row["score"]=predict(fit["rank"],row["features"])
        row["answerability"]=predict(fit["answerable"],row["features"])
        if not typed(q,row["span"]): row["score"]=0
        yield row

def calibrated(row,fit):
    p=max(.00001,min(.99999,row["score"]))
    return predict(fit["scale"],[1,math.log(p/(1-p)),row["generated"],row["answerability"]])

def decide926(v,q,texts,proposal,fit,books=None,digests=None,reader=None,academic=None):
    reasons=[preflight(q,t) for t in texts]
    if reasons and all(reasons):
        fix=correction(q,texts,books,digests)
        if fix: return fix
        return refusal(reasons[0],category="Contradicted" if any(r in DIRECTION for r in reasons) else "Insufficient")
    audit=[]
    pool=[]
    votes=defaultdict(set)
    for i,text in enumerate(texts):
        if reasons[i]:
            audit.append(f"#{i+1}: {reasons[i]}")
            continue
        pred=reader if reader is not None and len(texts)==1 else v.span(q,text)
        rows=sorted(ranked(q,text,proposal,pred,fit),key=lambda r:-r["score"])
        if not rows: continue
        best=rows[0]
        task=question_type(q)
        statistic_span=statistic(q,text)
        # Numerical evidence is a tie breaker, never a license to invent a result.
        if statistic_span:
            match=next((r for r in rows if r["span"]==statistic_span and r["margin"]>=1),None)
            if match and match["score"]>=best["score"]-.1:
                best=match
                audit.append(f"#{i+1} unique statistic confirmed")
        if task and best["score"]<fit["cutoff"] and best["margin"]>=1:
            # For scientific questions compare the isolated evidence sentence with
            # the paragraph instead of accepting an unrelated nearby number.
            lines=[s for s in re.split(r"(?<=[.!?])\s+",text) if best["span"] in s and s!=text]
            if lines:
                unit=max(lines,key=lambda s:len(words(s)&words(q)))
                retry=v.span(q,unit)
                if retry["span"]==best["span"] and retry["margin"]>3 and not preflight(q,unit):
                    retry_rows=list(ranked(q,unit,proposal,retry,fit))
                    if retry_rows and retry_rows[0]["score"]>best["score"]:
                        best=retry_rows[0]
                        audit.append(f"#{i+1} {task} sentence confirmed the same span")
        if academic and academic[i] and "scholar" in fit:
            # A short-answer ranker penalizes long methods passages. Rank the
            # evidence separately, keeping quote confidence distinct from relevance.
            scholar=fit["scholar"]
            primary=next((r for r in rows if r["extracted"]),None)
            if primary:
                relevance=predict(scholar["related"],primary["features"])
                spans=[r for r in rows if r["score"]>0]
                if spans and relevance>=.75 and primary["margin"]>0:
                    def joint(r):
                        return .5*r["score"]+.5*predict(scholar["rank"],r["features"])
                    preferred=max(spans,key=joint)
                    if preferred["score"]>=fit["cutoff"] or best["score"]<fit["cutoff"]:
                        best=preferred.copy()
                        if best["score"]<fit["cutoff"] and best["margin"]>=2 and best["extracted"]:
                            best["scientific"]=True
                            best["answerability"]=relevance
                        audit.append(f"#{i+1} scientific evidence relevance {relevance:.2f}")
        detail="; ".join(f'{r["span"][:44]} ({r["score"]:.2f})' for r in rows)
        audit.append(f"#{i+1} ranked: {detail}")
        if best["score"]>=fit["cutoff"]:
            votes[norm(best["span"])].add((digests and digests[i]) or norm(text))
        pool.append(dict(best,index=i))
    if not pool: return refusal("No literal candidate",audit=audit)
    def priority(r):
        return r["score"]-.012*r["index"]+.04*min(2,max(0,len(votes[norm(r["span"])])-1))
    pool.sort(key=priority,reverse=True)
    row=pool[0]
    i=row["index"]
    span=row["span"]
    if row["score"]<fit["cutoff"] and not row.get("scientific"):
        return refusal("Insufficient evidence for the highest-ranked candidate",i,audit=audit)
    competing=[r for r in pool[1:] if r["score"]>=fit["cutoff"] and priority(row)-priority(r)<.035
               and norm(r["span"])!=norm(span)]
    if competing:
        return dict(refusal("Different answers with similar evidence",i,"Ambiguous",audit),
                    alternatives=[dict(index=r["index"],span=r["span"]) for r in [row,competing[0]]])
    lines=[s for s in re.split(r"(?<=[.!?])\s+",texts[i]) if span in s]
    sentence=max(lines,key=lambda s:len(words(s)&words(q)),default=texts[i])
    scores=v.nli(sentence,f'The answer to "{q}" is {span}.')
    if scores["contradiction"]>.93:
        return dict(refusal("Answer sentence contradicts this span",i,"Contradicted",audit),**scores)
    confidence=calibrated(row,fit)
    confirmed=len(votes[norm(span)])>=2
    verified=not row.get("scientific") and confirmed and scores["entailment"]>=.8 and confidence>=.9
    reason="Matching excerpts and entailment" if verified else (
        "Reader and generator agree" if row["generated"] and row["extracted"] else
        "Literal generator proposal retained" if row["generated"] else "Reader span selected")
    if row.get("scientific"):
        reason="Scientific reader span; check against the original evidence"
    return dict(row,answer=span,category="Verified" if verified else "Supported",reason=reason,
                support=scores["entailment"],opposition=scores["contradiction"],
                confidence=confidence,audit=audit,**scores)
