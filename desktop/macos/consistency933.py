"""Offline reference experiment; preserve the original labels and profiles."""
import math
import re
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import anchor933 as prior
from anchor933 import anchor,event_variant,title_context,report,pool
from candidate933 import alternatives
from evidence933 import reader_signals
from fit923 import norm
from answerability928 import hypothesis


def relation_issue(q,line,span,text):
    reason = prior.relation_issue(q,line,span,text)
    if reason=="The reported count refers to a different population":
        requested = re.match(r"how many (\w+) were\b",q.strip(),re.I)
        reported = re.search(rf"\b{re.escape(span)} (\w+) were\b",line,re.I)
        if requested and reported:
            return (f"The source counts {reported[1]}, not specifically {requested[1]}. "
                    f"The requested count is not established. Evidence: {line}")
    return reason


def supported_boundary(q,text,span,draft,peer):
    question = q.strip().rstrip("?").lower()
    if question.startswith("how ") and draft.startswith("by "):
        verb = question.split()[-1]
        return verb.endswith("ed") and span.endswith(" "+verb+" "+draft)
    if question.startswith("what is an example ") or question.startswith("what is one example "):
        return draft.startswith(span+" for ") and peer["span"]==draft
    if question.startswith("what ") and draft.startswith(span+" that "):
        return peer["span"]==draft and span.startswith("the number of ")
    if question.startswith("by what other name "):
        return peer["span"]==draft and draft+", "+span+"," in text
    # Distinguish the object of a transformation from its resulting product.
    change = re.search(r"what are the (.+?) that can be transformed into (\w+) known as",question)
    if change:
        phrase = f"{change[1]} (e.g. {draft}) into {change[2]} called {span}"
        return phrase in text.lower()
    if question.startswith("which country's ") and draft.startswith(span+" "):
        return bool(re.search(rf"\b{re.escape(draft)}'s\b",text))
    return False


def refine(v,q,text,primary,scores,second,draft):
    selected = prior.refine(v,q,text,primary,scores,second,draft)
    if (selected is not primary or not second or not draft or draft==primary["span"]
            or draft not in scores or draft not in text or draft not in alternatives(primary)
            or draft not in alternatives(second)):
        return selected
    if not supported_boundary(q,text,primary["span"],draft,second):
        return selected
    return dict(primary,span=draft,margin=primary["margins"][primary["alternatives"].index(draft)])


def isolated(v,q,text,line,reader,peer,draft,span):
    if (not draft or not peer or line==text or min(reader["margin"],peer["margin"])<=0
            or not span==reader["span"]==peer["span"]==draft or line.count(span)!=1):
        return False
    for read in (v.span,v.secondary):
        result = read(q,line)
        if result["margin"]<2 or result["span"]!=span:
            return False
    return v.nli(line,hypothesis(q,span))["entailment"]>=.9


COUNTS = ((108,45),(176,46))
TOTALS = (426,196)


def supported(a,b,draft):
    span,other,proposal = map(norm,(a["span"],b["span"],draft))
    def contains(x,y):
        return " "+x+" " in " "+y+" "
    if not span or not contains(span,proposal):
        return False
    gap = reader_signals(a,b,a["span"])["competition"][0]
    return gap>=.125 or bool(other and b["margin"]>0 and
                              (contains(span,other) or contains(other,span)))


def counts():
    from academic933 import general,records
    table = [[0,0],[0,0]]
    totals = [0,0]
    for r,(_,k,_,_,_,draft,a,b) in zip(records("pro","925"),general("pro","925"),strict=True):
        if r["id"]!=k:
            raise ValueError("Unpaired development records")
        if r["x"] and r["p"]<.9:
            totals[1-r["y"]]+=1
            if supported(a,b,draft):
                table[int(r["x"][0])][1-r["y"]]+=1
    if tuple(totals)!=TOTALS:
        raise ValueError("Changed lower-tier population")
    return tuple(map(tuple,table))


def corroborate(p,agrees,a,b,draft):
    if p>=.9 or not supported(a,b,draft):
        return p
    hits,errors = COUNTS[int(agrees)]
    # Conditional pooling and a marginal evidence multiplier are correlated.
    # This heuristic requires independent checking; it is not a posterior.
    pooled = max(p,(p+(hits+1)/(hits+errors+2))/2)
    correct,incorrect = map(sum,zip(*COUNTS))
    ratio = (correct+1)*(TOTALS[1]+2)/((incorrect+1)*(TOTALS[0]+2))
    adjusted = -.9*math.expm1(ratio*math.log1p(-pooled/.9))
    return min(math.nextafter(.9,0.),adjusted)


if __name__=="__main__":
    from score928 import replay
    from release933 import compare
    if counts()!=COUNTS:
        raise ValueError("Changed development evidence")
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/consistency-pro.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare("pro","933","933",p0=True,review=True,recovery=True,
                          scope=True,document=True,anchor=True,consistency=True) else 1)
