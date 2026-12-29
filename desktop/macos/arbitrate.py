"""Strict 2.1: score only verbatim candidates. Never use an LLM as its own judge."""
import math
import re

def words(text):
    return set(re.findall(r"\w+", text.casefold()))

def premise(question, text, span):
    q, t = words(question), words(text)
    numbers = r"(?<!\w)\d+(?:[.,]\d+)*(?:\s*(?:mg|kg|km|ml|cm|mm|g|m|%)(?!\w))?"
    quantities = lambda s: {x.replace(" ", "") for x in re.findall(numbers, s.lower())}
    if quantities(question) - quantities(text):
        return "Unconfirmed date, quantity or unit"
    names = re.findall(r"\b[A-Z][\w-]*", question)
    if any(n.lower() not in t for n in names if n.lower() not in
           "a an the what when which where how who why whose whom in on at from by to for during according did does do is was were are has have can under".split()):
        return "Named entity absent from passage"
    negatives = {"not","never","neither","without","no","except"}
    sentences = [s for s in re.split(r"(?<=[.!?])\s+",text) if span in s]
    relevant = max(sentences or [text],key=lambda s:len(words(s)&q))
    if bool(negatives & q) != bool(negatives & words(relevant)):
        return "Possible negation conflict"
    # Check simple subject-verb-object reversals before extracting the object.
    for s, verb, obj in re.findall(r"\b([A-Z]\w+)\s+(\w+ed)\s+([A-Z]\w+)",question):
        if re.search(rf"\b{obj}\s+{verb}\s+{s}\b",text):
            return "Reversed relationship"
    return ""

def options(v, query, texts, proposal):
    result = []
    terms = words(query) - set("what who which when where why was were is are the of to a in".split())
    for i,text in enumerate(texts):
        reader = v.span(query,text)

        overlap = len(terms & words(text)) / max(1,len(terms))
        spans = [reader["span"]]
        if proposal and proposal in text and proposal.casefold() != spans[0].casefold():
            spans.append(proposal)
        for span in spans:
            if not span or span not in text or not any(c.isalnum() for c in span):
                continue
            conflict = premise(query,text,span)
            generated = span.casefold() == proposal.casefold()
            extracted = span == reader["span"]
            scores = v.nli(text, f'The answer to "{query}" is {span}.')
            reason = conflict or ("Contradictory evidence" if scores["contradiction"] >= .65 else "")
            features = [1, max(-3,min(3,reader["margin"]/5)), int(generated), int(extracted),
                        int(generated and extracted), overlap, scores["entailment"],scores["contradiction"],
                        min(1,len(span.split())/10), int(span.casefold() in query.casefold()),int(bool(conflict))]
            result.append(dict(index=i,span=span,margin=reader["margin"],features=features,
                               conflict=reason,generated=generated,extracted=extracted,**scores))
    return result

def choose(rows, policy):
    for row in rows:
        z = sum(a*b for a,b in zip(row["features"],policy["weights"],strict=True))
        row["confidence"] = 1/(1+math.exp(-z))
    if not rows:
        return dict(index=0,answer="",span="",margin=-1000,confidence=0,entailment=0,neutral=1,
                    contradiction=0,reason="No answer span")
    eligible = [r for r in rows if not r["conflict"]]
    best = max(eligible or rows,key=lambda r:r["confidence"]-.015*r["index"])
    reason = best["conflict"]
    if not reason and best["confidence"] < policy["cutoff"]:
        reason = "Insufficient answer confidence"
    if not reason and any(r["span"].casefold()!=best["span"].casefold() and
                          r["confidence"] >= best["confidence"]-.04 for r in eligible):
        reason = "Unresolved competing answers"
    label = "Generator and reader agree" if best["generated"] and best["extracted"] else (
        "Generator selected" if best["generated"] else "Reader selected")
    return dict(best,answer="" if reason else best["span"],reason=reason or label)
