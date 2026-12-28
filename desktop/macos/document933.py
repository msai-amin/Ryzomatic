"""Isolated Pro general-reader experiment. No benchmark labels at inference."""
import sys
import re
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import scope933 as prior
from scope933 import title_context,relation_issue,refine,report
from fit923 import norm
from candidate933 import alternatives


def event_variant(q,text,a,b):
    if (not a or not b or min(a["margin"],b["margin"])<=0 or not a["span"]
            or a["span"]!=b["span"] or a["span"] not in text):
        return q
    span = re.escape(a["span"])
    # A fronted location is not the actor. Require a literal participant
    # and event in a single clause before moving the modifier.
    m = re.fullmatch(r"((?:Which|What) (war|battle|campaign)) in ([A-Z]\w+) featured ([\w ]+)\?",q)
    if m and a["span"].lower().endswith(" "+m[2]):
        pattern = rf"\b{re.escape(m[4])} (?:fought|served|participated)(?: for [\w ]+)? in the {span} in {m[3]}\b"
        if re.search(pattern,text):
            return f"{m[1]} featured {m[4]} in {m[3]}?"
    return q


COUNTS = ((64,29),(107,43))


def corroborated(reader,peer):
    return (reader["margin"]>0 and bool(norm(reader["span"]))
            and norm(reader["span"]) in map(norm,alternatives(peer)))


def counts():
    from academic933 import records,general
    table = [[0,0],[0,0]]
    for r,(_,k,_,_,_,_,a,b) in zip(records("pro","925"),general("pro","925"),strict=True):
        if r["id"]!=k:
            raise ValueError("Unpaired forecasts")
        if r["x"] and r["p"]<.9 and not prior.strong(a) and corroborated(a,b):
            table[int(r["x"][0])][1-r["y"]]+=1
    return tuple(map(tuple,table))


def pool(p,agrees,reader,peer):
    if prior.strong(reader):
        return prior.compact(p,agrees,reader)
    if p>=.9 or not corroborated(reader,peer):
        return p
    hits,errors = COUNTS[int(agrees)]
    return max(p,(p+(hits+1)/(hits+errors+2))/2)


if __name__=="__main__":
    from release933 import compare
    from score928 import replay
    if counts()!=COUNTS or prior.counts()!=prior.COUNTS:
        raise ValueError("Unexpected development support")
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/document-pro.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare("pro","933","933",p0=True,review=True,recovery=True,scope=True,document=True) else 1)
