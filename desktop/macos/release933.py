"""Fail closed: report replay gains, misses and required independent evidence."""
import csv
import hashlib
import json
import re
import sys
import statistics
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import benchmark933


# Frozen 3b64da1 trial outcomes. Calibration may change only probabilities,
# never the six recovered exact answers, eleven refusals or high-tier members.
TRIAL_DECISIONS = {
    "std":"6b9f7e9ccac17df438177ad33a2c8c0ec6aea349a478ee7af0cfde8b9f8b096a",
    "pro":"3ea2ff4ecf60f685dbf81189882b85a3e1de21ab102714b29e0cc41360e0d990",
}


def decision_digest(records):
    digest = hashlib.sha256()
    for row in records:
        fields = [row[k] for k in ("id","exact","refused","category","trace")]
        fields.append(str(int(float(row["confidence"])>=.9)))
        digest.update((",".join(fields)+"\n").encode())
    return digest.hexdigest()


def rows(name):
    with open(name, newline="") as f:
        return list(csv.DictReader(f))


def evaluate(ed):
    return all([compare(ed, ref, science) for ref, science in [("932","932"), ("931","931"), ("928d","927")]])


def ece(returned):
    bins = [[] for _ in range(10)]
    for x in returned:
        p = float(x["confidence"])
        if not 0 <= p <= 1:
            raise ValueError("Invalid confidence")
        bins[min(9, int(10*p))].append(p-int(x["exact"]))
    return sum(abs(sum(b)) for b in bins)/len(returned)


def brier(items):
    return statistics.mean((float(x["confidence"])-int(x["exact"]))**2 for x in items)


def trial_retention(ed,trial,candidate,gate,*,recovered=False):
    if not recovered and decision_digest(trial)!=TRIAL_DECISIONS[ed]:
        raise ValueError("Changed review checkpoint")
    if [r["id"] for r in trial]!=[r["id"] for r in candidate]:
        raise ValueError("Unpaired trial")
    for field,value,part,label in [
            ("exact","1",slice(1500),"exact"),
            ("refused","0",slice(1500),"attempts"),
            ("refused","1",slice(1500,None),"refusals")]:
        old,new = [{r["id"] for r in records[part] if r[field]==value}
                   for records in (trial,candidate)]
        gate("trial "+label,f"gained {len(new-old)}, lost {len(old-new)}",not old-new)
    answered = [[r for r in data if r["refused"]=="0"] for data in (trial,candidate)]
    shared = [(a,b) for a,b in zip(trial,candidate,strict=True) if a["refused"]==b["refused"]=="0"]
    if not shared:
        raise ValueError("No shared trial answers")
    for label,metric,data in [("ECE",ece,answered),("shared ECE",ece,zip(*shared)),
                              ("shared Brier",brier,zip(*shared))]:
        old,new = map(metric,data)
        gate("trial "+label,f"{old:.5f} -> {new:.5f}",new<=old)
    def high(records):
        return {r["id"] for r in records if r["refused"]=="0" and float(r["confidence"])>=.9}
    before,after = high(trial),high(candidate)
    old_hits,new_hits = [{r["id"] for r in data if r["id"] in ids and r["exact"]=="1"}
                         for ids,data in ((before,trial),(after,candidate))]
    gate("trial high correct",f"lost {len(old_hits-new_hits)}",not old_hits-new_hits)
    gate("trial high precision",f"{len(old_hits)}/{len(before)} -> {len(new_hits)}/{len(after)}",
         bool(after) and len(new_hits)*len(before)>=len(old_hits)*len(after))


def compare(ed, ref, science_ref, *, p0=False, review=False, calibrated=False, conditioned=False,
            recovery=False, scope=False, document=False, anchor=False, consistency=False, guard=False,
            focus=False,boundary=False,revision=None):
    if revision is not None and (not boundary or revision not in ("aligned","constituent","transfer","fallback","blend","ceiling","support","interval","counter")):
        raise ValueError("Unknown boundary revision")
    if boundary and not focus:
        raise ValueError("Boundary requires focus comparison")
    if focus and not guard:
        raise ValueError("Focus requires guard comparison")
    if guard and not consistency:
        raise ValueError("Guard requires consistency comparison")
    if consistency and not anchor:
        raise ValueError("Consistency requires anchor comparison")
    if anchor and not document:
        raise ValueError("Anchor requires document comparison")
    if document and not scope:
        raise ValueError("Document trial requires scope comparison")
    if scope and (not recovery or ed!="pro"):
        raise ValueError("Scope requires Pro recovery")
    if sum((calibrated,conditioned,recovery))>1:
        raise ValueError("Conflicting calibration experiments")
    if (calibrated or conditioned or recovery) and not review:
        raise ValueError("Calibration experiments require review mode")
    if review:
        if not p0:
            raise ValueError("Review requires a paired P0 reference")
        print("Offline review against 1808f41 (paired replay only)")
    else:
        print("Against", "P0 checkpoint 1808f41 (science: 933)" if p0 else ref)
    passed = True

    def gate(label, value, ok):
        nonlocal passed
        passed &= ok
        print(ed, "PASS" if ok else "FAIL", label, value)

    prior = rows(f"results{ref}-{ed}.csv")
    root = Path(".build/933")
    prefix = "reliability" if calibrated else "review" if review else "p0"
    if conditioned:
        prefix = "conditioned"
    if recovery:
        prefix = "scope" if scope else "recovery"
    if document:
        prefix = "document"
    if anchor:
        prefix = "anchor"
    if consistency:
        prefix = "consistency"
    if guard:
        prefix = "guard"
    if focus:
        prefix = "focus"
    if boundary:
        prefix = revision or "boundary"
    new = rows(root/f"{prefix}-{ed}.csv" if p0 else f"results933-{ed}.csv")
    if p0:
        import checkpoint933
        prior = checkpoint933.baseline(ed)
        passed &= checkpoint933.compare(ed,prior,new)
    ids = json.loads(Path("questions926.json").read_text())
    if len(ids) != 3000 or len(set(ids)) != 3000 or [x["id"] for x in new] != ids or [x["id"] for x in prior] != ids:
        raise ValueError("Unpaired benchmark")
    if any(x["missing"] != str(int(i >= 1500)) for i, x in enumerate(new)):
        raise ValueError("Invalid labels")
    for r in new:
        if any(r[k] not in ("0", "1") for k in ("exact", "refused", "trace")):
            raise ValueError("Nonbinary labels")
        if r["exact"] == "1" and (r["refused"] == "1" or r["missing"] == "1"):
            raise ValueError("Inconsistent exact answer")
    for key, start, end, good, target in [
        ("exact", 0, 1500, "1", 1140 if ed == "std" else 1275),
        ("attempts", 0, 1500, "0", 1275 if ed == "std" else 1320),
        ("refusals", 1500, 3000, "1", 1470),
    ]:
        field = "exact" if key == "exact" else "refused"
        a, b = [{x["id"] for x in data[start:end] if x[field] == good} for data in (prior, new)]
        gate(key, f"{len(b)}/1500 gained {len(b-a)} lost {len(a-b)}", len(b) >= target and not a-b)
    answered = [x for x in new if x["refused"] == "0"]
    gate("trace", len(answered), all(x["trace"] == "1" for x in answered))

    error = ece(answered)
    if ref == "932" or p0:
        previous = ece([x for x in prior if x["refused"] == "0"])
        gate("ECE change", f"{(error-previous)*100:+.3f} pp", error <= previous)
    if p0:
        print(ed,"identical paired outcomes:",all(
            a[k]==b[k] for a,b in zip(prior,new,strict=True)
            for k in ("exact","refused","category","trace")))
        common = [(a,b) for a,b in zip(prior,new,strict=True) if a["refused"]==b["refused"]=="0"]
        if not common:
            raise ValueError("No shared answers")
        before,after = zip(*common)
        for label,metric in (("ECE",ece),("Brier",brier)):
            old_value,new_value = metric(before),metric(after)
            gate("shared "+label,f"{len(common)} answers: {old_value:.5f} -> {new_value:.5f}",new_value<=old_value)
    gate("replay ECE", f"{error:.3%}", error <= (.02 if ed == 'std' else .015))
    high = [r for r in answered if float(r["confidence"]) >= .90]
    hits = sum(r["exact"] == "1" for r in high)
    gate("high-confidence precision", f"{hits}/{len(high)}", bool(high) and hits >= .97*len(high))
    if p0:
        prior_high = [r for r in prior if r["refused"]=="0" and float(r["confidence"])>=.90]
        prior_hits = sum(r["exact"]=="1" for r in prior_high)
        gate("high-confidence precision retention",f"{prior_hits}/{len(prior_high)} -> {hits}/{len(high)}",
             bool(prior_high and high) and hits*len(prior_high)>=prior_hits*len(high))
    false_accepts = [r for r in answered if r["missing"] == "1"]
    gate("false accepts", len(false_accepts), len(false_accepts) <= 30)
    if ed == "pro":
        consensus = sum(r["prior_agreement"] == "1" for r in false_accepts)
        gate("three-way false accepts", consensus, consensus <= 10)
        if p0:
            old = {r["id"] for r in prior[1500:] if r["prior_agreement"]=="1" and r["refused"]=="0"}
            remaining = {r["id"] for r in false_accepts if r["prior_agreement"]=="1"}
            gate("consensus retention", f"resolved {len(old-remaining)}, introduced {len(remaining-old)}",
                 len(old)==10 and not remaining-old)
    if review:
        if recovery:
            trial_retention(ed,rows(root/f"review-{ed}.csv"),new,gate)
            evidence = revision in ("support","interval","counter")
            baselines = [
                (scope,"recovery","6685779896b427e0f7a08ea284ea827c51f5c3c7cbe81f77fb1fb220ed15b6d7"),
                (document,"scope","a3376e5302494ead6fde7693b35bef5dc3114067eb60d177ba3a7bb74b4eb979"),
                (anchor,"document","8bf7ce6a55de8b319c92ce6cce8effc0660033af1bb2cab3c32846a41f16751a"),
                (consistency,"anchor","12a8d2aff2658a320a5787fcdb626c5a3843ded69907f0c7fc019dff6eedd749"),
                (guard,"consistency","8cfb67b719fa70c73bfbbcba685123c392dd24c96ef7fc0e6db481814fa7805d"),
                (focus,"guard","7bb1faf66cc654d525762249a36292afb801501f3a3839de3c24b832557b94cc"),
                (boundary,"focus","19d2e556de05179a1414d34dbd01dd25ea21f87a4ce526eeb1b6ed860528f418"),
                (revision,"boundary","bac9416c3c1fe400db720e845277f704d498eb5c744ad751cd124b2a11528cd6"),
                (evidence or revision in ("constituent","transfer","fallback","blend","ceiling"),"aligned","3f9875c97e81eba12b53b054e7c571bd03e05680cc2be8094ca3eeaf4ae32f83"),
                (evidence or revision in ("transfer","fallback","blend","ceiling"),"constituent","7d1a6b26132e8b995498e593b3f62bb5f190023595d4a983e886203d403db11b"),
                (evidence or revision in ("blend","ceiling"),"transfer","31d6fa15a904b3d645960f8b99667c49bed15e3ef758d9455f711f8fec681e7c"),
                (evidence or revision=="ceiling","fallback","0e25b8ea06252df956fb22bb729019db4b5268cc16c1b902315a8de348865076"),
                (evidence,"blend","1d7966038103e267d42f26fffa3c6aa179768b5e3bd5aa4ccfac30a59e651f50"),
                (evidence,"ceiling","82662e00967397c5e101f8286080ad2a67b3b2a02f41d55c97c55eb6015f98da"),
                (revision in ("interval","counter"),"support","6f4624f0f5f61f8f22c2d4a0b54b3e179121a83518aff5739f0a7c4855817f43"),
                (revision=="counter","interval","ba95a13625ce1750dbb58f15d19a83cefaa8a6ca30f2da582f92b7a39de95b37"),
            ]
            for required,label,digest in baselines:
                if not required:
                    continue
                frozen = root/f"{label}-pro.csv"
                if hashlib.sha256(frozen.read_bytes()).hexdigest()!=digest:
                    raise ValueError(f"Changed {label} baseline")
                trial_retention(ed,rows(frozen),new,
                                lambda k,v,ok,name=label: gate(name+" "+k,v,ok),recovered=True)
        else:
            gate("trial outcomes and high-tier membership",len(new),decision_digest(new)==TRIAL_DECISIONS[ed])
        return passed
    science = rows(root/f"p0-science-{ed}.csv" if p0 else f"science933-{ed}.csv")
    reference = rows(f"science{science_ref}-{ed}.csv")
    if [[x["dataset"],x["id"],x["target"]] for x in science] != [[x["dataset"],x["id"],x["target"]] for x in reference]:
        raise ValueError("Changed science inputs")
    for name, size, goal in [("SciFact",188,.8), ("QASPER",250,.4 if ed == "std" else .5), ("SciQ",250,.85 if ed == "std" else .88)]:
        subset = [x for x in science if x["dataset"] == name]
        n = sum(x["correct"] == "1" for x in subset)
        lost = sum(x["dataset"] == name and x["correct"] == "1" and y["correct"] != "1"
                   for x,y in zip(reference,science))
        gate(name, f"{n}/{size} lost {lost}", len(subset) == size and n/size >= goal and not lost)
    if ref != "932" and not p0:
        return passed
    probes = root/"probes.log"
    gate("three PDF runs", probes, probes.exists() and probes.read_text().splitlines() == ["Locations 200"]*3)
    for mode in ("small", "corpus", "independent"):
        path = root / f"{'p0-' if p0 else ''}{ed}-{mode}.log"
        log = path.read_text() if path.exists() else ""
        gate(mode+" suite", path, log.rstrip().endswith("EXIT 0 ORPHANS 0"))
        if mode != "independent":
            refs = set(re.findall(r"METRIC PDF QA (\S+) correct true located true", log))
            gate(mode+" references", len(refs), refs == {"transformer", "bert"})
            if mode == "corpus":
                result = re.search(r"METRIC locations (\d+) of 200", log)
                gate("locations", result[1] if result else "-", bool(result and int(result[1]) == 200))
        else:
            try:
                fingerprint = benchmark933.freeze()
            except (ValueError, FileNotFoundError) as e:
                gate("independent inputs", str(e), False)
                continue
            pdf = re.findall(r"METRIC PDF reviewed (\S+) correct (\w+) located (\w+)", log)
            tasks = re.findall(r"METRIC independent (\d+) (\S+) (\w+)", log)
            gate("blind input", fingerprint, "EVALUATION "+fingerprint in log)
            gate("reviewed PDFs", len(pdf), len(set(x[0] for x in pdf)) == len(pdf) == 500 and
                 sum(x[1:] == ("true","true") for x in pdf) >= 475 and sum(x[2]=="true" for x in pdf) >= 495)
            gate("independent cases", len(tasks), [int(x[0]) for x in tasks] == list(range(9500)))
            for name, floor in {"false-premise":.98,"unanswerable":.98,"answerable":.76 if ed=="std" else .85,
                                "claim":.8,"science":.4 if ed=="std" else .5}.items():
                group = [x for x in tasks if x[1] == name]
                gate(name, len(group), len(group)==benchmark933.QUOTAS[name] and
                     sum(x[2]=="true" for x in group) >= floor*len(group))
    modes = ("strict",) if p0 else ("strict", "offline", "large", "library", "shutdown")
    for mode in modes:
        path = root / f"{'p0-' if p0 else ''}{ed}-{mode}.log"
        log = path.read_text() if path.exists() else ""
        ok = log.rstrip().endswith("EXIT 0 ORPHANS 0")
        if mode in ("large", "library", "shutdown"):
            count = 500 if mode == "shutdown" else 3
            ok = ok and f"Successful launches: {count} of {count}" in log and (
                log.count("Saved both files: true") == count and "Fallback:" not in log
                and "reentrant operation" not in log)
        gate(mode, path, ok)
    if p0:
        return passed
    for name, limit in (("cold",1.5),("repeat",.4)):
        path = root / f"{ed}-{name}.log"
        log = path.read_text() if path.exists() else ""
        prefix = r"Home: repeat\n" if name == "repeat" else ""
        values = [float(x) for x in re.findall(prefix+r"METRIC first window: ([\d.]+) seconds",log)]
        total = 20 if name == "repeat" else len(values)
        gate(name, len(values), len(values)>=10 and statistics.median(values)<=limit and
             log.count("Saved both files: true")==total and "Fallback:" not in log and log.rstrip().endswith("EXIT 0 ORPHANS 0") and
             f"Successful launches: {total} of {total}" in log)
    return passed


if __name__ == "__main__":
    if "--p0" in sys.argv:
        results = [compare(ed,"933","933",p0=True) for ed in ("std","pro")]
    else:
        results = [evaluate(ed) for ed in ("std","pro")]
    sys.exit(0 if all(results) else 1)
