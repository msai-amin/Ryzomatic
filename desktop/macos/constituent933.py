"""Offline syntax experiment on supported literal answers only."""
import re
import sys

from aligned933 import (anchor,event_variant,title_context,report,pool,refine,
                        isolated,relation_issue,corroborate,focus,rescore,run,norm)

RATES = ((324,479),(253,411))


def rates():
    from academic933 import general,records
    totals = [[0,0],[0,0]]
    for row,(_,key,_,_,gold,draft,a,b) in zip(records("pro","925"),general("pro","925"),strict=True):
        if row["id"]!=key:
            raise ValueError("Unpaired development readers")
        if not row["x"] or row["p"]>=.9 or b["margin"]<=0:
            continue
        for pair,x in zip(totals,(b["span"],draft)):
            if x and (a["span"] in x or x in a["span"]):
                pair[0]+=int(norm(x) in map(norm,gold))
                pair[1]+=1
    return tuple(map(tuple,totals))


def phrase_confidence(p,phrase,primary,peer,draft):
    if p>=.9 or not peer or peer["margin"]<=0:
        return p
    for (hits,total),x in zip(RATES,(peer["span"],draft)):
        if x and norm(x)==norm(phrase) and (primary["span"] in x or x in primary["span"]):
            return max(p,(hits+1)/(total+2))
    return p


def constituent(question,text,span,proposal,peer):
    if not peer or not span or span not in text:
        return span
    q = question.strip().rstrip("?").strip().lower()
    other = peer["span"].rstrip(".").strip()
    draft = proposal.rstrip(".")
    strong = peer["margin"]>0 and bool(other)
    if draft and draft in text:
        # A cloze asks for the completion, not the repeated predicate.
        if (other==draft and span.endswith(" "+draft) and q.endswith((" is"," are"," was"," were"))
                and q.split()[-4:]==span[:-len(draft)].lower().split()[-4:]):
            return draft
        # Examples are part of the cited list, not a substitute for its head.
        if (q.startswith("what types of ") and draft.startswith(span+" ")
                and other and draft.endswith(" such as "+other)):
            return draft
    if not strong:
        return span
    if span==draft==other:
        if (q.startswith(("how high ","how tall ","how long ","how far "))
                and not re.search(r"\b(?:in|to|and) (?:feet|miles|inches|ft|mi|in)\b",q)):
            units = re.fullmatch(r"([\d,.]+ (?:m|km|cm)) \([\d,.]+ (?:ft|mi|in)\)",span)
            if units:
                return units[1]
        if q.startswith("how old ") and re.fullmatch(r"[\d,.]+ (?:million |billion )?years ago",span):
            return span.removesuffix(" ago")
        if q.startswith("for how many years ") and re.fullmatch(r"\d[\d,]*",span):
            duration = "at least "+span+" years"
            if duration in text and text.count(span)==1:
                return duration
    # A plural subject connected by "both" requires both conjuncts.
    if (re.search(r"\bwhich \w+(?: \w+)?s$",q) and other.startswith(span+" and ") and other+" both " in text
            and re.fullmatch(r"\w+ and \w+",other)):
        return other
    if (q.startswith("where ") and other=="in "+span and "("+other+")" in text):
        return other
    if (q.startswith("where ") and draft=="in "+span and span.startswith(other+" and ")):
        return draft
    if other in span:
        if (q.startswith("what is the name of ") and span.startswith(other+" ")
                and other+" was the first " in text and "first" in q.split()):
            return other
        if q.startswith("what is ") and other.startswith("*") and span.endswith(" as "+other):
            return other
        # Keep the subject before a parenthetical gloss and passive predicate.
        passive = re.fullmatch(re.escape(other)+r" [–—] [^–—]+ [–—] (?:was|were) (\w+)ed\b.*",span)
        if passive and q.startswith("what did ") and passive[1].lower() in q.split():
            return other
        if (q.startswith("what did ") and " name " in q and " now " not in q
                and re.match(re.escape(other)+r"\.{3,} now called ",span)):
            return other
        if q.startswith("what goal ") and span=="to "+other:
            return other
        if q.startswith("what does ") and span=="requirements for "+other and "," in other:
            return other
        if q.startswith("what use ") and draft.startswith("for use in ") and span.endswith(draft):
            return draft.removeprefix("for ")
    return span


if __name__=="__main__":
    if rates()!=RATES:
        raise ValueError("Changed development rates")
    sys.exit(0 if run("constituent",sys.modules[__name__]) else 1)
