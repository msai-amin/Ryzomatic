"""Pro P0 trial: estimate exactness for nested proposals, not a bonus for nesting."""
from collections import defaultdict
import math
import sys
from statistics import mean

import blend933
import calibrate933
import ceiling933
import draftgate933
import fallback933
import guard933
import holdout933
import reference933
import release933
import reserve933
from fallback933 import (anchor,event_variant,title_context,report,pool,refine,isolated,
                         relation_issue,corroborate,focus,constituent,phrase_confidence)
from fresh933 import ROOT,digest

LIMIT = 0.8658307958650628


def development():
    # Use the same cold start as inference, before any draft-gate uplift.
    blocked = set(calibrate933.replay_questions())
    scores = calibrate933.gate_scores()
    rows = []
    for k,r in calibrate933.cache("925").items():
        if r["query"] not in blocked and r["p"]<scores[k]:
            rows.append(dict(source="general",doc=r["document"],p=r["p"],y=r["y"]))
    for domain,data in blend933.snapshots("development").items():
        weak = calibrate933.weak_batch(domain,"development")
        for name,batch in (("development",data),("weak-"+domain,weak)):
            evidence = calibrate933.cache(name)
            for a,b in zip(*batch[1:],strict=True):
                p,q = blend933.pair(a,b)
                if p<q:
                    if calibrate933.lookup(a,evidence) is None:
                        raise ValueError("Missing development support")
                    rows.append(dict(source=domain,doc=a["document"],p=p,y=a["exact"]))
    return rows


def fit(rows):
    # One vote per document. Each source must independently support a
    # reduction. The Wilson-style interval is heuristic for fractional votes.
    sources = defaultdict(lambda:defaultdict(list))
    for r in rows:
        if not r["doc"] or r["y"] not in (0,1):
            raise ValueError("Missing document or invalid target")
        sources[r["source"]][r["doc"]].append(r["y"])
    if set(sources)!={"general","reference","narrative"}:
        raise ValueError("Incomplete development sources")
    seen = set()
    upper = []
    z = 1.96
    for docs in sources.values():
        n = len(docs)
        if n<5 or seen.intersection(docs):
            raise ValueError("Insufficient independent documents")
        seen.update(docs)
        rate = mean(map(mean,docs.values()))
        width = z*math.sqrt(n*rate*(1-rate)+z*z/4)
        upper.append((n*rate+z*z/2+width)/(n+z*z))
    return max(upper)


def adjust(p,eligible,limit):
    if not 0<=p<=1 or not 0<=limit<=1:
        raise ValueError("Invalid confidence or bound")
    # At the tier ceiling the old gate could not produce a strict increase.
    # The paired path detects activations by comparing the two forecasts.
    return min(p,limit) if eligible and p<math.nextafter(.9,0.) else p


def rescore(p,before,after,primary,peer,draft):
    base = fallback933.rescore(p,before,after,primary,peer,draft)
    return adjust(base,draftgate933.eligible(after,primary,peer,draft),LIMIT)


def paired_score(p,q,_x,limit):
    # In pinned predictions, a strict increase identifies a gate activation.
    # Never carry the historical size of that increase into this estimate.
    return adjust(p,p<q,limit)


def validate(rows):
    folds = {doc:i%5 for i,doc in enumerate(sorted({r["doc"] for r in rows}))}
    predictions = defaultdict(list)
    for fold in range(5):
        limit = fit([r for r in rows if folds[r["doc"]]!=fold])
        for r in rows:
            if folds[r["doc"]]==fold:
                predictions[r["source"]].append((r["y"],r["p"],adjust(r["p"],True,limit)))
    passed = True
    for source,values in predictions.items():
        batches = [[dict(exact=v[0],confidence=v[i]) for v in values] for i in (1,2)]
        for metric in (release933.brier,release933.ece):
            a,b = map(metric,batches)
            print("development",source,len(values),metric.__name__,a,b)
            passed &= b<=a
    return passed


def replay():
    passed = calibrate933.replay(LIMIT,revision="interval",score=paired_score)
    for name in ("fallback","support","interval"):
        rows = [r for r in release933.rows(ROOT/f"{name}-pro.csv") if r["refused"]=="0"]
        deficit = math.fsum(int(r["exact"])-float(r["confidence"]) for r in rows)
        print(name,"replay ECE",release933.ece(rows),"Brier",release933.brier(rows),
              "correct minus expected",deficit)
    return passed


def compare(label,results,features,previous):
    candidate = calibrate933.adjusted(results,features,LIMIT,paired_score)
    support = calibrate933.adjusted(results,features,previous)
    passed = True
    for name,baseline in zip(("guard","fallback","transfer","support"),[*results,support],strict=True):
        print("batch",label,"vs",name)
        ok = holdout933.compare((baseline,candidate))
        print("result",label,name,ok)
        passed &= ok
    return passed


def check_drafts():
    previous = calibrate933.fit(calibrate933.training())
    passed = True
    for name in [*map(str,range(len(reference933.FROZEN))),"validation"]:
        features = calibrate933.cache(name)
        for domain,results in blend933.snapshots(name).items():
            passed &= compare(name+" "+domain,results,features,previous)
    for domain in ("reference","narrative"):
        results = calibrate933.weak_batch(domain,"validation")
        features = calibrate933.cache("weak-"+domain)
        new = calibrate933.adjusted(results,features,LIMIT,paired_score)
        ok = ceiling933.compare_targeted(results[:2],new)
        print("result targeted",domain,ok)
        passed &= ok
    passed &= compare("science",*calibrate933.science_results(),previous)
    for domain,(results,features) in reserve933.snapshots().items():
        passed &= compare("reserve "+domain,results,features,previous)
    return passed


def verify_reserve():
    groups = reserve933.checked_sample()
    drafts = blend933.checked(reserve933.DRAFTS,reserve933.DRAFT_HASH)["drafts"]
    for domain,(results,features) in reserve933.snapshots().items():
        expected = calibrate933.adjusted(results,features,LIMIT,paired_score)
        actual, = holdout933.predict(groups[domain],(sys.modules[__name__],),drafts=drafts)
        for row,new in zip(expected,actual,strict=True):
            if new["answer"]:
                new["answer"] = digest(new["answer"])
            if any(new[k]!=value for k,value in row.items()):
                raise ValueError("Live reserve decision differs from snapshot")
        print("Verified",domain,len(actual),flush=True)


if __name__=="__main__":
    if sys.argv[1:] not in (["--fit"],["--verify-replay"],["--verify-reserve"],["--drafts"],["--checkpoint"]):
        sys.exit("Expected --fit, --verify-replay, --verify-reserve, --drafts or --checkpoint")
    rows = development()
    limit = fit(rows)
    print("Documents",len({r["doc"] for r in rows}),"upper envelope",limit)
    if not math.isclose(limit,LIMIT,rel_tol=1e-14):
        raise ValueError("Changed cross-domain estimate")
    passed = validate(rows)
    if sys.argv[1:]==["--fit"]:
        sys.exit(0 if passed else 1)
    if sys.argv[1:]==["--verify-reserve"]:
        verify_reserve()
        sys.exit(0)
    if sys.argv[1:]==["--verify-replay"]:
        ok = replay()
        calibrate933.verify_replay(limit,trial=sys.modules[__name__])
        sys.exit(0 if ok else 1)
    passed &= replay()
    passed &= check_drafts()
    if "--checkpoint" in sys.argv:
        calibrate933.audit_splits()
        calibrate933.verify_replay(limit,trial=sys.modules[__name__])
        verify_reserve()
        passed &= reference933.reader_checkpoint((guard933,sys.modules[__name__]))
    sys.exit(0 if passed else 1)
