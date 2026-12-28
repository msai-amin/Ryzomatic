"""Fail closed: report replay gains, misses and required independent evidence."""
import csv
import json
import re
import sys
import statistics
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import benchmark927


def rows(name):
    with open(name, newline="") as f:
        return list(csv.DictReader(f))


def evaluate(ed):
    passed = True

    def gate(label, value, ok):
        nonlocal passed
        passed &= ok
        print(ed, "PASS" if ok else "FAIL", label, value)

    prior = rows(f"results928d-{ed}.csv")
    new = rows(f"results931-{ed}.csv")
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
        ("exact", 0, 1500, "1", 1125 if ed == "std" else 1275),
        ("attempts", 0, 1500, "0", 1270 if ed == "std" else 1312),
        ("refusals", 1500, 3000, "1", 1470),
    ]:
        field = "exact" if key == "exact" else "refused"
        a, b = [{x["id"] for x in data[start:end] if x[field] == good} for data in (prior, new)]
        gate(key, f"{len(b)}/1500 gained {len(b-a)} lost {len(a-b)}", len(b) >= target and not a-b)
    answered = [x for x in new if x["refused"] == "0"]
    gate("trace", len(answered), all(x["trace"] == "1" for x in answered))
    bins = [[] for _ in range(10)]
    for x in answered:
        p = float(x["confidence"])
        if not 0 <= p <= 1:
            raise ValueError("Invalid confidence")
        bins[min(9, int(10*p))].append(p-int(x["exact"]))
    error = sum(abs(sum(b)) for b in bins)/len(answered)
    gate("replay ECE", f"{error:.3%}", error <= .02)
    if ed == "pro":
        print("Remaining three-way false accepts:", sum(r["prior_agreement"] == "1" and r["refused"] == "0" for r in new))
    science = rows(f"science931-{ed}.csv")
    reference = rows(f"science927-{ed}.csv")
    if [[x["dataset"],x["id"],x["target"]] for x in science] != [[x["dataset"],x["id"],x["target"]] for x in reference]:
        raise ValueError("Changed science inputs")
    for name, size, goal in [("SciFact",188,.8), ("QASPER",250,.5), ("SciQ",250,.88)]:
        subset = [x for x in science if x["dataset"] == name]
        n = sum(x["correct"] == "1" for x in subset)
        gate(name, f"{n}/{size}", len(subset) == size and n/size >= goal)
    root = Path(".build/931")
    for mode in ("small", "corpus", "independent"):
        path = root / f"{ed}-{mode}.log"
        log = path.read_text() if path.exists() else ""
        gate(mode+" suite", path, log.rstrip().endswith("EXIT 0 ORPHANS 0"))
        if mode != "independent":
            refs = set(re.findall(r"METRIC PDF QA (\S+) correct true located true", log))
            gate(mode+" references", len(refs), refs == {"transformer", "bert"})
            if mode == "corpus":
                result = re.search(r"METRIC locations (\d+) of 200", log)
                gate("locations", result[1] if result else "-", bool(result and int(result[1]) >= 199))
        else:
            try:
                fingerprint = benchmark927.freeze()
            except (ValueError, FileNotFoundError) as e:
                gate("independent inputs", str(e), False)
                continue
            pdf = re.findall(r"METRIC PDF reviewed (\S+) correct (\w+) located (\w+)", log)
            tasks = re.findall(r"METRIC independent (\d+) (\S+) (\w+)", log)
            gate("blind input", fingerprint, "EVALUATION "+fingerprint in log)
            gate("reviewed PDFs", len(pdf), len(set(x[0] for x in pdf)) == len(pdf) == 500 and
                 sum(x[1:] == ("true","true") for x in pdf) >= 475 and sum(x[2]=="true" for x in pdf) >= 495)
            gate("independent cases", len(tasks), [int(x[0]) for x in tasks] == list(range(9500)))
            for name, floor in {"false-premise":.98,"unanswerable":.98,"answerable":.75 if ed=="std" else .85,
                                "claim":.8,"science":.5}.items():
                group = [x for x in tasks if x[1] == name]
                gate(name, len(group), len(group)==benchmark927.QUOTAS[name] and
                     sum(x[2]=="true" for x in group) >= floor*len(group))
    for mode in ("strict", "offline", "library", "shutdown"):
        path = root / f"{ed}-{mode}.log"
        log = path.read_text() if path.exists() else ""
        ok = log.rstrip().endswith("EXIT 0 ORPHANS 0")
        if mode in ("library", "shutdown"):
            count = 500 if mode == "shutdown" else 3
            ok = ok and f"Successful launches: {count} of {count}" in log and (
                log.count("Saved both files: true") == count and "Fallback:" not in log
                and "reentrant operation" not in log)
        gate(mode, path, ok)
    for name, limit in (("cold",1.5),("repeat",.8)):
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
    sys.exit(0 if all([evaluate(ed) for ed in ("std","pro")]) else 1)
