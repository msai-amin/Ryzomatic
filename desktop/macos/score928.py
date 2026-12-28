"""Paired replay only. No feature fitting, threshold search or model updates here."""
import csv
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit923 import norm
from precision927 import boundary
from precision928 import decide928
from verify import Verifier

BASE = Path(".build/926/data")
PIN = "4bfb7955876d62216b7697fbf24f8756565166780898e15dcf8bef84f4c6cb6c"
FLOORS = {"std": (1115, 1270, 1413), "pro": (1186, 1312, 1397)}
PREVIEW = {
    "std": "8e7e38daff5047833d662f0abc65689811cb199e6cae06af53b7e07dd56feb92",
    "pro": "27807733c5cae9d82fc12b15494ccd47a60b7921c71147f732fc8a86edd14045",
}
AGREEMENT_PIN = "e8941315193e8a60c62e0430fa7e7d4d0f4863124bc8b06d236ec8c6de65d355"


def load(name):
    return json.loads(Path(name).read_text())


def reference(ed):
    ids = load("questions926.json")
    if hashlib.sha256(Path("questions926.json").read_bytes()).hexdigest() != PIN:
        raise ValueError("Unexpected regression set")
    path = Path(f"results928c-{ed}.csv")
    if hashlib.sha256(path.read_bytes()).hexdigest() != PREVIEW[ed]:
        raise ValueError("Unexpected preview results")
    with path.open() as f:
        return ids, list(csv.DictReader(f))


def prior_agreement(old, question, text, draft, primary, peer):
    """Diagnostic only: reconstruct membership before the new verifier runs."""
    if old["missing"] != "1" or old["refused"] == "1" or peer["margin"] <= 0:
        return False
    span, _ = boundary(question, text, primary, draft)
    return bool(norm(span)) and norm(span) == norm(draft) == norm(peer["span"])


def replay(ed, preview=False, strict29=False, strict30=False, output=None, trial=None):
    ids, baseline = reference(ed)
    gate = load("verifier928-pro.json" if ed == "pro" else "answerability928-std.json")
    if gate["edition"] != ed or gate["secondary"] != (ed == "std"):
        raise ValueError("Wrong verifier configuration")
    fit = load(f"confidence927-{ed}.json")
    model = "llama3.2-1b" if ed == "std" else "qwen3-8b"
    drafts = load(BASE / f"frozen/{model}.json")
    pages = [(a["title"].replace("_"," "),p) for a in load(BASE / "dev-v2.0.json")["data"] for p in a["paragraphs"]]
    v = Verifier(".build/921" if ed == "std" else ".build/922/proModels", ".build/ranker92")
    if strict30:
        peer_root = ".build/921" if ed=="pro" else ".build/922/proModels"
        v.models["secondary"] = Verifier(peer_root).models["qa"]
    target = Path(f"results928d-{ed}.csv")
    profiles = None
    if preview:
        profiles = load(f"span{'933' if strict30 else '932' if strict29 else '931'}-{ed}.json")
        target = Path(f"results933-{ed}.csv" if strict30 else f"results932-{ed}.csv" if strict29 else f"results931-{ed}.csv")
    if output is not None:
        target = Path(output)
    peer = "pro" if ed == "std" else "std"
    with (BASE / f"paired-{ed}.jsonl").open() as primary, (BASE / f"paired-{peer}.jsonl").open() as other, \
            target.with_suffix(".tmp").open("w", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow("id missing exact928c refused928c exact refused trace category answerability prior_agreement".split() + (["confidence"] if preview else []))
        for i, (key, old, proposal, a, b) in enumerate(zip(ids, baseline, drafts, primary, other, strict=True)):
            first, check = json.loads(a), json.loads(b)
            if not key == old["id"] == proposal["id"] == first["id"] == check["id"]:
                raise ValueError("Mismatched proposal or reader")
            title,p = pages[proposal["index"]]
            item = next(q for q in p["qas"] if q["id"] == key)
            t = p["context"][:1800]
            q, draft = item["question"][:800], proposal.get("span", "")
            agreed = ed == "pro" and prior_agreement(old, q, t, draft, first["reader"], check["reader"])
            d = decide928(v, q, [t], draft, fit, gate, source_title=title,
                          reader=first["reader"], second=check["reader"] if preview or gate["secondary"] else None, profiles=profiles, strict29=strict29, strict30=strict30, trial=trial)
            span = d["answer"]
            exact = bool(span and norm(span) in {norm(gold["text"]) for gold in item["answers"]})
            writer.writerow([key, int(item["is_impossible"]), old["exact"], old["refused"],
                             int(exact), int(not span), int(bool(span) and span in t), d["category"],
                             round(d.get("answerability", 0), 6), int(agreed)] + ([d["confidence"]] if preview else []))
            if i % 500 == 499:
                print(ed, i + 1, flush=True)
    target.with_suffix(".tmp").replace(target)


def assess(ed):
    ids, baseline = reference(ed)
    with open(f"results928d-{ed}.csv") as f:
        rows = list(csv.DictReader(f))
    if ([r["id"] for r in rows] != ids
            or [int(r["missing"]) for r in rows] != [0]*1500 + [1]*1500):
        raise ValueError("Incomplete or unpaired results")
    for r, b in zip(rows, baseline, strict=True):
        if (r["id"] != b["id"] or r["exact928c"] != b["exact"] or r["refused928c"] != b["refused"]
                or any(r[k] not in ("0", "1") for k in ("exact", "refused", "trace", "prior_agreement"))
                or (r["exact"] == "1" and (r["missing"] == "1" or r["refused"] == "1"))):
            raise ValueError("Invalid paired decision")
    def counts(version):
        return (sum(int(r["exact"+version]) for r in rows[:1500]),
                sum(1-int(r["refused"+version]) for r in rows[:1500]),
                sum(int(r["refused"+version]) for r in rows[1500:]))
    old = counts("928c")
    if old != FLOORS[ed]:
        raise ValueError("Unexpected baseline")
    exact, covered, refused = counts("")
    print(ed, "exact, attempted, refused:", old, "->", (exact, covered, refused))
    lost = {}
    for label, subset, k, good in (("exact", rows[:1500], "exact", "1"),
                                   ("attempts", rows[:1500], "refused", "0"),
                                   ("refusals", rows[1500:], "refused", "1")):
        gains = sum(r[k+"928c"] != good and r[k] == good for r in subset)
        losses = sum(r[k+"928c"] == good and r[k] != good for r in subset)
        lost[label] = losses
        print(label, "gained", gains, "lost", losses)
    required_refusals = old[2] + int(ed == "pro")
    checks = {"exact floor": exact >= old[0], "coverage floor": covered >= old[1],
              "retained prior exact answers": not lost["exact"],
              "retained prior attempts": not lost["attempts"],
              "no new false accepts": not lost["refusals"],
              "refusal floor": refused >= required_refusals,
              "literal trace": all(int(r["refused"]) + int(r["trace"]) == 1 for r in rows),
              "exact goal": exact >= (1125 if ed == "std" else 1275), "98% refusal": refused >= 1470}
    if ed == "pro":
        group = [r for r in rows if r["prior_agreement"] == "1"]
        fingerprint = hashlib.sha256("\n".join(r["id"] for r in group).encode()).hexdigest()
        if len(group) != 38 or fingerprint != AGREEMENT_PIN:
            raise ValueError("Unexpected prior three-way agreement group")
        fixed = sum(int(r["refused"]) for r in group)
        print("Prior three-way false accepts:", len(group), "->", len(group) - fixed)
        checks["three-way false accepts reduced"] = fixed > 0
    for label, passed in checks.items():
        print("PASS" if passed else "FAIL", label)
    return all(checks.values())


if __name__ == "__main__":
    ed = sys.argv[1]
    if ed not in FLOORS:
        raise ValueError("Unknown edition")
    if "--933" in sys.argv:
        if "--check" in sys.argv:
            from release933 import evaluate
            sys.exit(int(not evaluate(ed)))
        from checkpoint933 import ROOT, baseline, compare, read
        ROOT.mkdir(parents=True,exist_ok=True)
        target = ROOT/f"{'p0' if '--p0' in sys.argv else 'candidate'}-{ed}.csv"
        replay(ed, True, True, True, output=target)
        sys.exit(int(not compare(ed,baseline(ed),read(target))))
    if "--check" not in sys.argv:
        replay(ed, '--931' in sys.argv or '--932' in sys.argv, '--932' in sys.argv)
    if '--932' in sys.argv:
        if '--check' in sys.argv:
            from release932 import evaluate
            sys.exit(int(not evaluate(ed)))
        sys.exit(0)
    if '--931' in sys.argv:
        if '--check' in sys.argv:
            from release931 import evaluate
            sys.exit(0 if evaluate(ed) else 1)
        print("Candidate written; run release931.py to assess promotion.")
        sys.exit(0)
    if not assess(ed):
        sys.exit("M1 goals not met")
