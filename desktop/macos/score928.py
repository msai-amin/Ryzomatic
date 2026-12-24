"""Paired replay only. No feature fitting, threshold search or model updates here."""
import csv
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit923 import norm
from precision928 import decide928
from verify import Verifier

BASE = Path(".build/926/data")
PIN = "4bfb7955876d62216b7697fbf24f8756565166780898e15dcf8bef84f4c6cb6c"
FLOORS = {"std": (1070, 1210, 1296), "pro": (1180, 1308, 1387)}


def load(name):
    return json.loads(Path(name).read_text())


def replay(ed):
    ids = load("questions926.json")
    if hashlib.sha256(Path("questions926.json").read_bytes()).hexdigest() != PIN:
        raise ValueError("Unexpected regression set")
    gate = load(f"answerability928-{ed}.json")
    if gate["edition"] != ed or gate["secondary"] != (ed == "std"):
        raise ValueError("Wrong verifier configuration")
    fit = load(f"confidence927-{ed}.json")
    model = "llama3.2-1b" if ed == "std" else "qwen3-8b"
    drafts = load(BASE / f"frozen/{model}.json")
    with open(f"results927-{ed}.csv") as f:
        baseline = list(csv.DictReader(f))
    pages = [p for a in load(BASE / "dev-v2.0.json")["data"] for p in a["paragraphs"]]
    v = Verifier(".build/921" if ed == "std" else ".build/922/proModels")
    target = Path(f"results928-{ed}.csv")
    with (BASE / f"paired-{ed}.jsonl").open() as primary, (BASE / "paired-pro.jsonl").open() as pro, \
            target.with_suffix(".tmp").open("w", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow("id missing exact927 refused927 exact refused trace category answerability".split())
        for i, (key, old, proposal, a, b) in enumerate(zip(ids, baseline, drafts, primary, pro, strict=True)):
            first, check = json.loads(a), json.loads(b)
            if not key == old["id"] == proposal["id"] == first["id"] == check["id"]:
                raise ValueError("Mismatched proposal or reader")
            p = pages[proposal["index"]]
            item = next(q for q in p["qas"] if q["id"] == key)
            t = p["context"][:1800]
            d = decide928(v, item["question"][:800], [t], proposal.get("span", ""), fit, gate,
                          reader=first["reader"], second=check["reader"] if gate["secondary"] else None)
            span = d["answer"]
            exact = bool(span and norm(span) in {norm(gold["text"]) for gold in item["answers"]})
            writer.writerow([key, int(item["is_impossible"]), old["exact"], old["refused"],
                             int(exact), int(not span), int(bool(span) and span in t), d["category"],
                             round(d.get("answerability", 0), 6)])
            if i % 500 == 499:
                print(ed, i + 1, flush=True)
    target.with_suffix(".tmp").replace(target)


def assess(ed):
    with open(f"results928-{ed}.csv") as f:
        rows = list(csv.DictReader(f))
    if ([r["id"] for r in rows] != load("questions926.json")
            or [int(r["missing"]) for r in rows] != [0]*1500 + [1]*1500):
        raise ValueError("Incomplete or unpaired results")
    def counts(version):
        return (sum(int(r["exact"+version]) for r in rows[:1500]),
                sum(1-int(r["refused"+version]) for r in rows[:1500]),
                sum(int(r["refused"+version]) for r in rows[1500:]))
    old = counts("927")
    if old != FLOORS[ed]:
        raise ValueError("Unexpected baseline")
    exact, covered, refused = counts("")
    print(ed, "exact, attempted, refused:", old, "->", (exact, covered, refused))
    checks = {"exact floor": exact >= old[0], "coverage floor": covered >= old[1],
              "refusal improvement": refused > old[2],
              "literal trace": all(int(r["refused"]) + int(r["trace"]) == 1 for r in rows),
              "exact goal": exact >= (1125 if ed == "std" else 1275), "98% refusal": refused >= 1470}
    for label, passed in checks.items():
        print("PASS" if passed else "FAIL", label)
    return all(checks.values())


if __name__ == "__main__":
    ed = sys.argv[1]
    if ed not in FLOORS:
        raise ValueError("Unknown edition")
    if "--check" not in sys.argv:
        replay(ed)
    if not assess(ed):
        sys.exit("M1 goals not met")
