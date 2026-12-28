"""Offline Pro reference-only trial for rescoring literal constituents."""
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from focus933 import (anchor,event_variant,title_context,report,pool,refine,
                      isolated,relation_issue,corroborate,focus)
from fit923 import norm

LOWER = (426,622)
CONSTITUENTS = ((16,31),(16,22))


def majority(before,after):
    return int(2*len(after.split())>=len(before.split()))


def counts():
    from academic933 import general,records
    lower = [0,0]
    groups = [[0,0],[0,0]]
    for r,(_,key,_,_,gold,f,a,b) in zip(records("pro","925"),general("pro","925"),strict=True):
        if r["id"]!=key:
            raise ValueError("Unpaired development rows")
        if not r["x"] or r["p"]>=.9:
            continue
        lower[0]+=r["y"]
        lower[1]+=1
        span,draft = a["span"],f.rstrip(".")
        if draft and draft in span and norm(draft)!=norm(span) and b["margin"]>0:
            group = groups[majority(span,draft)]
            group[0]+=int(norm(draft) in map(norm,gold))
            group[1]+=1
    return tuple(lower),tuple(map(tuple,groups))


def rescore(p,before,after,primary,peer,draft):
    if p>=.9:
        return p
    if before!=after:
        hits,total = CONSTITUENTS[majority(before,after)]
        return (hits+1)/(total+2)
    if not peer or primary["margin"]<=0:
        return p
    # Compare the original reader predictions, before draft-driven reranking.
    # A reranker choosing the draft cannot independently corroborate it.
    answer = norm(primary["span"])
    if not answer:
        return p
    if (peer["margin"]>0 or len(primary["span"].split())>7) and answer not in (
            norm(peer["span"]),norm(draft)):
        return p
    hits,total = LOWER
    # Mixing weight selected on earlier replay diagnostics, not the reserved batch.
    return max(p,(p+3*(hits+1)/(total+2))/4)


if __name__=="__main__":
    from score928 import replay
    from release933 import compare
    if counts()!=(LOWER,CONSTITUENTS):
        raise ValueError("Unexpected calibration counts")
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/boundary-pro.csv"),trial=sys.modules[__name__])
    passed = compare("pro","933","933",p0=True,review=True,recovery=True,scope=True,
                     document=True,anchor=True,consistency=True,guard=True,focus=True,boundary=True)
    sys.exit(0 if passed else 1)
