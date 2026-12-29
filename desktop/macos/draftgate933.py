"""Offline Pro calibration trial. Reader-only results have no draft vote."""
import math
import sys

import fallback933 as prior
from boundary933 import LOWER
from fallback933 import (anchor,event_variant,title_context,report,pool,refine,
                            isolated,relation_issue,corroborate,focus,run,norm,
                            constituent,phrase_confidence)


AGREEMENT = (95,22)


def counts():
    from academic933 import general,records
    result = [0,0]
    for row,(_,key,_,_,_,draft,a,b) in zip(records("pro","925"),general("pro","925"),strict=True):
        if row["id"]!=key:
            raise ValueError("Unpaired development readers")
        if (row["x"] and row["p"]<.9 and min(a["margin"],b["margin"])>0
                and norm(draft) and norm(a["span"])==norm(b["span"])==norm(draft)):
            result[1-row["y"]]+=1
    return tuple(result)


def nested(a,b):
    return bool(a and b and (" "+a+" " in " "+b+" " or " "+b+" " in " "+a+" "))


def eligible(after,primary,peer,draft):
    if not draft or not peer or min(primary["margin"],peer["margin"])<=0:
        return False
    pivot = norm(peer["span"])
    return all(nested(pivot,norm(s)) for s in (draft,primary["span"],after))


def rescore(p,before,after,primary,peer,draft):
    base = prior.rescore(p,before,after,primary,peer,draft)
    if base>=.9 or not eligible(after,primary,peer,draft):
        return base
    # Trial only: transfer the smoothed exact-agreement likelihood ratio
    # to nested spans. The link cannot promote a lower-tier answer.
    hits,misses = AGREEMENT
    correct,total = LOWER
    ratio = (hits+1)*(total-correct+2)/((misses+1)*(correct+2))
    return min(math.nextafter(.9,0.),-.9*math.expm1(ratio*math.log1p(-base/.9)))


if __name__=="__main__":
    import constituent933
    if counts()!=AGREEMENT or constituent933.rates()!=constituent933.RATES:
        raise ValueError("Changed development rates")
    sys.exit(0 if run("transfer",sys.modules[__name__]) else 1)
