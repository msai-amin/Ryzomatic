"""Offline Pro trial. Do not transfer agreement to a third span."""
import sys
from pathlib import Path

import boundary933 as prior
from boundary933 import (anchor,event_variant,title_context,report,pool,refine,
                         isolated,relation_issue,corroborate,focus,norm)


def rescore(p,before,after,primary,peer,draft):
    if before==after and peer and min(peer["margin"],primary["margin"])>0:
        first,second,answer = map(norm,(primary["span"],peer["span"],after))
        if not answer or (first!=second and answer not in (first,second)):
            return p
        # A peer matching the literal draft can support the final answer
        # even when the primary reader proposed a different constituent.
        if answer==second==norm(draft):
            hits,total = prior.LOWER
            return max(p,(p+3*(hits+1)/(total+2))/4)
    return prior.rescore(p,before,after,primary,peer,draft)


def run(name,trial):
    from score928 import replay
    from release933 import compare
    if prior.counts()!=(prior.LOWER,prior.CONSTITUENTS):
        raise ValueError("Unexpected calibration counts")
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(f".build/933/{name}-pro.csv"),trial=trial)
    return compare("pro","933","933",p0=True,review=True,recovery=True,scope=True,
                   document=True,anchor=True,consistency=True,guard=True,focus=True,
                   boundary=True,revision=name)


if __name__=="__main__":
    sys.exit(0 if run("aligned",sys.modules[__name__]) else 1)
