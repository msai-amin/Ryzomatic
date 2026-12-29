"""Isolate missing-draft handling from any new confidence boosts."""
import sys

import constituent933 as prior
from constituent933 import (anchor,event_variant,title_context,report,pool,refine,
                            isolated,relation_issue,corroborate,focus,run,norm,
                            constituent,phrase_confidence)


def rescore(p,before,after,primary,peer,draft):
    if not draft or not norm(draft):
        return p
    return prior.rescore(p,before,after,primary,peer,draft)


if __name__=="__main__":
    if prior.rates()!=prior.RATES:
        raise ValueError("Changed development rates")
    sys.exit(0 if run("fallback",sys.modules[__name__]) else 1)
