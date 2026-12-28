"""Offline Pro experiment: constrain boosts when support is disputed."""
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import consistency933 as prior
from consistency933 import (anchor,event_variant,title_context,report,pool,
                            refine,isolated,relation_issue)
from fit923 import norm

DISPUTED = (108,146)
DISAGREEMENT = (181,302)


def counts():
    from academic933 import general,records
    hits = total = 0
    low_hits = low_total = 0
    for r,(_,key,_,_,_,draft,a,b) in zip(records("pro","925"),general("pro","925"),strict=True):
        if key!=r["id"]:
            raise ValueError("Unpaired development records")
        if r["x"] and not r["x"][0] and r["p"]<.9:
            low_hits += r["y"]
            low_total += 1
        if (r["x"] and b["margin"]>0 and not r["x"][0]
                and prior.supported(a,b,draft)):
            hits += r["y"]
            total += 1
    if (low_hits,low_total)!=DISAGREEMENT:
        raise ValueError("Changed disagreement population")
    return hits,total


def corroborate(p,agrees,a,b,draft):
    if p>=.8 or not draft:
        return p
    # Negative-margin alternatives do not confirm an already likely answer.
    if b["margin"]<=0 and p>=.5:
        return p
    # Partial agreement is not a second vote. For strong primary spans,
    # pool weak estimates with the lower-tier disagreement base rate.
    if not prior.supported(a,b,draft):
        if agrees or a["margin"]<3:
            return p
        hits,total = DISAGREEMENT
        return max(p,(p+(hits+1)/(total+2))/2)
    if not agrees and norm(a["span"])!=norm(draft):
        hits,total = DISPUTED
        if p>=(hits+1)/(total+2):
            return p
    return min(.8,prior.corroborate(p,agrees,a,b,draft))


if __name__=="__main__":
    from score928 import replay
    from release933 import compare
    if counts()!=DISPUTED or prior.counts()!=prior.COUNTS:
        raise ValueError("Development support changed")
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/guard-pro.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare("pro","933","933",p0=True,review=True,recovery=True,scope=True,
                          document=True,anchor=True,consistency=True,guard=True) else 1)
