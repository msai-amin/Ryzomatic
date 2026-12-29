"""Paired reporting trial on the unchanged interval decisions. No draft similarity features."""
from collections import defaultdict
import csv
import math
from statistics import mean
import sys

import blend933
import calibrate933 as prior
import ceiling933
import counter933 as source
import guard933
import holdout933
import interval933
import reference933
import release933
import reserve933
import weak933
from fresh933 import ROOT,digest
from precision927 import evidence_unit
from score928 import norm

PINS = {
    "0":"805b6ed57c945090bbd6c0411fea19d4ee8196e206473b65990daf5ff43f6be0",
    "1":"d64678fbc7b0ca46d1f25bd52b476d5a05f6777c3c2af22055fb862dda1df0dc",
    "2":"37dcd32e7c0f8dc3192740683606bd408db1f4115a6bd80648add9edb232e658",
    "3":"21116b68e61d0a4658ca2c6285642c915d2c985dfae10bd3b0392e4c4a990699",
    "4":"03a2daf751000ab15abeecafe5a50efc519e1d48215d82317e051186508e14cf",
    "5":"769a934c6244b1af764f888a3980c4e8df87008a725a492e603b49b99634dec8",
    "925":"2df2ddaa3fa2882e1fd2eebba84906ae69537f50a655ce779cb9a86581055359",
    "926":"a6af60cf1e9e94a2f5201616b123ec49fa215e9bff29d90aac78fbdb3df4c62e",
    "development":"5b1e2bcedc6f98b880b7399c0f0ce39f504f6097ee62edea6ad87c7e91f9e8a2",
    "independent":"36421ea2e94afd5cb8150d231fe4d92343d08c60d6250c31ee6b421684c65875",
    "reserve":"e1b497d68104cd7bed2299efe9c87a0b1d740beb52311ea04ee0fcffe806d496",
    "science":"b3a233d22a51f2aea55a825f8f92b9228428804f7bc86d43e2b8c0fd8a08930a",
    "validation":"a4a5789932756446f3b8d26717fdcba85712874aeb6701a993479766ccaf59c2",
    "weak-narrative":"6fffbecac0c205ac3666f4ff653defd00b2f5f35e6d4915e0efef4c92340f5da",
    "weak-reference":"1308e55f27204caf2a91a9a659dd3770ef7d897de942e0c7b61a9a0ff554ce7c",
}
INTERVAL_PIN = "ba95a13625ce1750dbb58f15d19a83cefaa8a6ca30f2da582f92b7a39de95b37"
FROZEN = 0.7844961240310078


def cache(name):
    return blend933.checked(source.path(name),PINS[name])


def follows(test):
    if not test:
        return False
    if len(test)!=2 or any(r["removed"] is None for r in test):
        return False
    return (all(r["followed"] and math.isfinite(r["margin"]) and math.isfinite(r["removed"])
                and r["margin"]>0 for r in test)
            and any(r["removed"]<=0 for r in test))


def verified(test,primary_match,relevance):
    # A replacement alone can make an arbitrary phrase salient. Also
    # require the original boundaries, relevance and a negative control.
    return bool(primary_match and math.isfinite(relevance) and relevance>0
                and follows(test) and all(r["margin"]>r["removed"] for r in test))


def lookup(k,p,answer,features,probes):
    x,r = features.get(k),probes.get(k)
    if x is None and r is None:
        return False
    if (not x or not r or not answer or x["answer"]!=answer or r["answer"]!=answer
            or not 0<=p<.9 or p!=r["p"]):
        raise ValueError("Unpaired intervention or changed forecast")
    return verified(r["test"],x["x"]["full0_match"],x["x"]["relevance"])


def training(*,both=False):
    blocked = set(prior.replay_questions())
    data = []
    original = prior.cache("925")
    tests = cache("925")
    scores = prior.gate_scores()
    for k,r in original.items():
        if r["query"] not in blocked:
            p = interval933.adjust(r["p"],r["p"]<scores[k],interval933.LIMIT)
            supported = lookup(k,p,r["answer"],original,tests)
            if both:
                supported &= bool(r["x"]["full1_match"])
            data.append(("general",r["document"],p,r["y"],supported))
    for domain,results in blend933.snapshots("development").items():
        for name,batch in (("development",results),("weak-"+domain,prior.weak_batch(domain,"development"))):
            features,tests = prior.cache(name),cache(name)
            base = prior.adjusted(batch,features,interval933.LIMIT,interval933.paired_score)
            for r in base:
                k,p = r["id"],r["confidence"]
                if k in features:
                    supported = lookup(k,p,r["answer"],features,tests)
                    if both:
                        supported &= bool(features[k]["x"]["full1_match"])
                    data.append((domain,r["document"],p,r["exact"],supported))
    return data


def fit(data,*,conservative=False):
    docs = defaultdict(list)
    for _,doc,_,y,supported in data:
        if not doc or y not in (0,1):
            raise ValueError("Missing document or invalid exact outcome")
        if supported:
            docs[doc].append(y)
    if len(docs)<5:
        raise ValueError("Insufficient independent corroboration")
    if conservative:
        # Diagnostic only: document votes may be fractional, so this
        # Wilson-style lower estimate is not a formal confidence interval.
        n = len(docs)
        rate = mean(map(mean,docs.values()))
        z = 1.96
        return (n*rate+z*z/2-z*math.sqrt(n*rate*(1-rate)+z*z/4))/(n+z*z)
    return (sum(map(mean,docs.values()))+1)/(len(docs)+2)


def forecast(p,supported,estimate):
    if not 0<=p<=1 or not 0<=estimate<=1:
        raise ValueError("Invalid forecast")
    if not supported or p>=.9:
        return p
    return max(p,min(estimate,math.nextafter(.9,0.)))


def live(v,q,text,primary,decision,has_draft,estimate):
    # The old reader-only path is frozen. The intervention never receives
    # a generator span, score, label or source identifier.
    p,answer = decision["confidence"],decision["answer"]
    if not has_draft or not answer or p>=min(.9,estimate):
        return decision
    if primary["margin"]<=0 or norm(primary["span"])!=norm(answer):
        return decision
    sentence,_ = evidence_unit(q,text,answer)
    supported = verified(source.probe(v,q,text,answer),True,v.relevance(q,sentence))
    return dict(decision,confidence=forecast(p,supported,estimate))


def validate(data,*,conservative=False):
    folds = {d:i%5 for i,d in enumerate(sorted({r[1] for r in data}))}
    scores = [fit([r for r in data if folds[r[1]]!=i],conservative=conservative) for i in range(5)]
    groups = defaultdict(list)
    for domain,doc,p,y,supported in data:
        groups[domain].append((p,forecast(p,supported,scores[folds[doc]]),y))
    passed = True
    for domain,rows in groups.items():
        batches = [[dict(exact=r[2],confidence=r[i]) for r in rows] for i in (0,1)]
        print("development",domain,len(rows),"changed",sum(a!=b for a,b,_ in rows))
        for metric in (release933.brier,release933.ece):
            a,b = map(metric,batches)
            print(metric.__name__,a,b)
            passed &= b<=a
    return passed


def ece_lower_bound(answers,can_raise):
    # By the triangle inequality ECE >= absolute mean residual. Allow every
    # eligible score to reach .9, even though the actual tier is open there.
    if not answers:
        raise ValueError("No returned answers")
    deficit = math.fsum(int(r["exact"])-float(r["confidence"]) for r in answers)
    room = math.fsum(max(0.,.9-float(r["confidence"])) for r in answers if r["id"] in can_raise)
    return room,max(0.,deficit-room)/len(answers)


def diagnostic():
    # Do not use regression outcomes, the deficit or the ceiling in scoring.
    data = training(both=True)
    limit = fit(data,conservative=True)
    print("dual-reader diagnostic",sum(r[-1] for r in data),"documents",
          len({r[1] for r in data if r[-1]}),"lower estimate",limit)
    validate(data,conservative=True)
    tests,features = cache("926"),prior.cache("926")
    rows = [r for r in release933.rows(ROOT/"interval-pro.csv") if r["refused"]=="0"]
    eligible = {k for k,r in tests.items() if follows(r["test"])}
    room,bound = ece_lower_bound(rows,eligible)
    print("broad positive controls",len(eligible),"headroom",room,"ECE lower bound",bound)
    def qualifies(r,x,probes):
        k = r["id"]
        return (k in x and bool(x[k]["x"]["full1_match"])
                and lookup(k,float(r["confidence"]),x[k]["answer"],x,probes))
    applicable = [float(r["confidence"]) for r in rows if qualifies(r,features,tests)]
    print("dual-reader replay",len(applicable),"below estimate",sum(p<limit for p in applicable))
    held = []
    for name,_,results,x in batches():
        probes = cache(name)
        base = prior.adjusted(results,x,interval933.LIMIT,interval933.paired_score)
        held.extend(r["confidence"] for r in base if qualifies(r,x,probes))
    print("dual-reader validation",len(held),"below estimate",sum(p<limit for p in held))


def replay(estimate):
    path = ROOT/"interval-pro.csv"
    if reserve933.fingerprint(path)!=INTERVAL_PIN:
        raise ValueError("Changed interval replay")
    rows = release933.rows(path)
    probes,features = cache("926"),prior.cache("926")
    if probes.keys()!=features.keys():
        raise ValueError("Incomplete intervention coverage")
    out = ROOT/"counter-pro.csv"
    changes = 0
    with out.with_suffix(".tmp").open("w",newline="") as f:
        writer = csv.DictWriter(f,fieldnames=list(rows[0]),lineterminator="\n")
        writer.writeheader()
        for row in rows:
            k,p = row["id"],float(row["confidence"])
            if k in probes:
                if row["refused"]!="0":
                    raise ValueError("Unexpected intervention on refusal")
                ok = lookup(k,p,features[k]["answer"],features,probes)
                probes.pop(k)
                row["confidence"] = forecast(p,ok,estimate)
                changes+=p!=row["confidence"]
            writer.writerow(row)
        if probes:
            raise ValueError("Unused replay evidence")
    out.with_suffix(".tmp").replace(out)
    returned = [r for r in rows if r["refused"]=="0"]
    print("replay changed",changes,"ECE",release933.ece(returned),"Brier",release933.brier(returned))
    return release933.compare("pro","933","933",p0=True,review=True,recovery=True,scope=True,
                              document=True,anchor=True,consistency=True,guard=True,focus=True,
                              boundary=True,revision="counter")


def adjusted(results,features,probes,estimate):
    base = prior.adjusted(results,features,interval933.LIMIT,interval933.paired_score)
    new = []
    for r in base:
        p = r["confidence"]
        ok = lookup(r["id"],p,r["answer"],features,probes)
        new.append(dict(r,confidence=forecast(p,ok,estimate)))
    return base,new


def batches():
    for name in [*map(str,range(len(reference933.FROZEN))),"validation"]:
        features = prior.cache(name)
        for domain,results in blend933.snapshots(name).items():
            yield name,domain,results,features
    for domain in ("reference","narrative"):
        name = "weak-"+domain
        yield name,domain,prior.weak_batch(domain,"validation"),prior.cache(name)
    yield "science","literal",*prior.science_results()
    for name,groups in (("reserve",reserve933.snapshots()),("independent",source.snapshots())):
        for domain,(results,features) in groups.items():
            yield name,domain,results,features


def check(estimate):
    previous = prior.fit(prior.training())
    passed = True
    for name,domain,results,features in batches():
        base,new = adjusted(results,features,cache(name),estimate)
        changed = sum(a["confidence"]!=b["confidence"] for a,b in zip(base,new,strict=True))
        print("changes",name,domain,changed)
        if name.startswith("weak-"):
            ok = ceiling933.compare_targeted(results[:2],new)
            ok &= ceiling933.compare_targeted((results[0],base),new)
            print("result",name,ok)
            passed &= ok
            continue
        support = prior.adjusted(results,features,previous)
        for label,before in zip(("guard","fallback","transfer","support","interval"),
                                [*results,support,base],strict=True):
            print("batch",name,domain,"vs",label)
            ok = holdout933.compare((before,new))
            print("result",name,domain,label,ok)
            passed &= ok
    return passed


def verify(estimate):
    v,predict = weak933.engine()
    actual = {r["id"]:float(r["confidence"]) for r in release933.rows(ROOT/"counter-pro.csv")}
    checked = cache("926")
    for k,q,t,title,draft,a,b,_ in source.inputs("926"):
        original = predict(q,t,title,a,b,draft,interval933)
        new = live(v,q,t,a,original,bool(draft),estimate)
        if (new!=dict(original,confidence=actual[k]) or
                digest(new["answer"])!=checked.pop(k)["answer"]):
            raise ValueError("Changed replay decision or score")
    if checked:
        raise ValueError("Incomplete live replay")
    print("Verified all eligible replay answers",flush=True)
    groups,_ = source.independent()
    drafts = blend933.checked(source.DRAFTS,source.DRAFT_HASH)["drafts"]
    for domain,(results,features) in source.snapshots().items():
        _,expected = adjusted(results,features,cache("independent"),estimate)
        for (item,t,title),row in zip(groups[domain],expected,strict=True):
            q,k = item["question"],item["id"]
            a,b = v.span(q,t),v.secondary(q,t)
            original = predict(q,t,title,a,b,drafts[k],interval933)
            new = live(v,q,t,a,original,bool(drafts[k]),estimate)
            answer = digest(new["answer"]) if new["answer"] else ""
            if (k!=row["id"] or answer!=row["answer"] or
                    new!=dict(original,confidence=row["confidence"])):
                raise ValueError("Changed independent prediction")
        print("Verified",domain,len(expected),flush=True)


if __name__=="__main__":
    if sys.argv[1:] not in (["--fit"],["--drafts"],["--checkpoint"],["--verify"],["--diagnostic"]):
        sys.exit("Expected --fit, --drafts, --verify, --diagnostic or --checkpoint")
    if "--diagnostic" in sys.argv:
        diagnostic()
        sys.exit(0)
    data = training()
    estimate = fit(data)
    print("development",len(data),"estimate",estimate)
    if not math.isclose(estimate,FROZEN,rel_tol=1e-14):
        raise ValueError("Changed fit")
    if "--verify" in sys.argv:
        verify(estimate)
        sys.exit(0)
    passed = validate(data)
    if "--fit" not in sys.argv:
        passed &= replay(estimate)
        passed &= check(estimate)
    if "--checkpoint" in sys.argv:
        prior.audit_splits()
        verify(estimate)
        passed &= reference933.reader_checkpoint((guard933,interval933))
    sys.exit(0 if passed else 1)
