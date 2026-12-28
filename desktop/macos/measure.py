"""Paired span-level evaluation. Run with the packaged Python interpreter."""
import csv
import json
import re
import sys
import tarfile
import zipfile
from pathlib import Path

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here))
from verify import Verifier, decide

base = Path(sys.argv[1])
root = base / "data"
edition = sys.argv[3] if len(sys.argv)>3 else None
v = Verifier(Path(".build/922/proModels") if edition=="pro" else base)
if edition:
    from evidence923 import resolve, scientific
    strict30 = "--933" in sys.argv
    strict29 = strict30 or "--932" in sys.argv
    preview = strict29 or "--931" in sys.argv
    recovery = preview or "--927" in sys.argv
    new = recovery or "--926" in sys.argv
    current = new or "--925" in sys.argv
    if current:
        from precision925 import decide925, classify
        fit = json.loads((here/("confidence925-"+edition+".json")).read_text())
    latest = current or "--924" in sys.argv
    if latest:
        from precision924 import decide924
        profile = json.loads((here/("confidence-"+edition+".json")).read_text())
    cal = json.loads((here/"calibration-std.json").read_text())
    if edition=="pro": cal.update(json.loads((here/"calibration-pro.json").read_text()))
    weights = json.loads((here/"science-weights.json").read_text())
    policy = json.loads((here/("policy-"+edition+".json")).read_text())


    if new:
        from precision926 import decide926
        from science926 import classify
        weights = json.loads((here/"science926.json").read_text())
        fit = json.loads((here/f"confidence926-{edition}.json").read_text())
        fit["scholar"] = json.loads((here/f"scholar926-{edition}.json").read_text())
    if recovery:
        from precision927 import decide927
        from science927 import classify
        weights = json.loads((here/"science927.json").read_text())
        fit = json.loads((here/f"confidence927-{edition}.json").read_text())

    if preview:
        from evidence931 import classify
        if strict29:
            from evidence932 import classify
        if strict30:
            from evidence933 import classify
        from precision928 import decide928
        gate = json.loads((here/("verifier928-pro.json" if edition == "pro" else "answerability928-std.json")).read_text())
        profiles = json.loads((here/f"span{'933' if strict30 else '932' if strict29 else '931'}-{edition}.json").read_text())
        v.ranker = Path(".build/ranker92")
        v.models["secondary"] = Verifier(".build/921" if edition == "pro" else ".build/922/proModels").models["qa"]

def norm(s):
    return " ".join(w for w in re.sub(r"[^\w\s]", "", s.lower()).split() if w not in {"a","an","the"})


def science():
    with tarfile.open(root / "scifact.tgz") as archive:
        claims = list(map(json.loads, archive.extractfile("data/claims_dev.jsonl")))
        docs = {str(d["doc_id"]): d["abstract"] for d in map(json.loads, archive.extractfile("data/corpus.jsonl"))}
    rows = []
    for c in claims:
        if not c["evidence"]:
            continue
        key, annotations = next(iter(c["evidence"].items()))
        annotation = annotations[0]
        proof = " ".join(docs[key][i] for i in annotation["sentences"])
        scores = (classify if current else scientific)(v,c["claim"],proof,weights) if edition else v.nli(proof,c["claim"])
        predicted = max(scores, key=scores.get)
        gold = {"SUPPORT":"entailment", "CONTRADICT":"contradiction"}[annotation["label"]]
        rows.append(["SciFact", c["id"], gold, predicted, int(gold == predicted)])
    print("SciFact", len(rows), sum(r[-1] for r in rows), flush=True)
    with tarfile.open(root / "qasper.tgz") as archive:
        papers = json.load(archive.extractfile("qasper-dev-v0.3.json"))
    questions = []
    for paper in papers.values():
        for item in paper["qas"]:
            ans = item["answers"][0]["answer"]
            spans = ans.get("extractive_spans", [])
            if len(spans) == 1 and ans["evidence"]:
                questions.append((item["question_id"], item["question"], " ".join(ans["evidence"]), spans[0]))
    with zipfile.ZipFile(root / "sciq.zip") as archive:
        sciq = json.loads(archive.read("SciQ dataset-2 3/test.json"))
    simple = [(i,x["question"],x["support"],x["correct_answer"]) for i,x in enumerate(sciq)
              if x["support"] and x["correct_answer"].lower() in x["support"].lower()]
    for name, group in [("QASPER",questions), ("SciQ",simple)]:
        for key, question, context, expected in group[:250 if edition and current else 100]:
            if edition:
                args = (v,question[:800],[context[:1800]],"",policy,cal)
                answer = (decide928(*args[:4], fit, gate, academic=[True], profiles=profiles, strict29=strict29, strict30=strict30) if preview else decide927(*args[:4],fit,academic=[True]) if recovery else decide926(*args[:4],fit,academic=[True]) if new else decide925(*args,profile,fit) if current else decide924(*args,profile) if latest else resolve(*args))["answer"]
            else:
                result = v.check(question, [context])
                answer = decide(result, "", threshold)
            rows.append([name,key,"extractive", "answered" if answer else "abstained", int(norm(answer)==norm(expected))])
        subset = [r for r in rows if r[0] == name]
        print(name, len(subset), sum(x[-1] for x in subset), flush=True)
    with (Path((".build/933/p0-science-" if strict30 and "--p0" in sys.argv else "science933-" if strict30 else "science932-" if strict29 else "science931-" if preview else "science927-" if recovery else "science926-" if new else "science925-" if current else "science924-" if latest else "science923-")+edition+".csv") if edition else root / "science.csv").open("w", newline="") as f:
        writer = csv.writer(f,lineterminator="\n")
        writer.writerow(["dataset","id","target","decision","correct"])
        writer.writerows(rows)


def trials(split):
    pages = [p for article in json.loads((root / "dev-v2.0.json").read_text())["data"] for p in article["paragraphs"]]
    questions = {q["id"]:q for p in pages for q in p["qas"]}
    folder = root / split
    paths = sorted(folder.glob("*-?b.json"))
    alternate = root / (split + "-template/qwen3-4b.json")
    if alternate.exists() and (split == "holdout" or len(json.loads(alternate.read_text())) == 100):
        paths.append(alternate)
    signals = {}
    for path in paths:
        model = path.stem + ("-matched" if path == alternate else "")
        records = json.loads(path.read_text())
        assert len(records) == (100 if split=="calibration" else 500)
        rows = []
        for row in records:
            key = row["id"]
            q = questions[key]
            source = pages[row["index"]]["context"][:1800]
            if key not in signals:
                signals[key] = v.check(q["question"],[source])
            rows.append((row,signals[key],{norm(a["text"]) for a in q["answers"]},source))
        yield model, rows


def evaluate(rows, threshold):
    outcomes = []
    for row, signal, gold, text in rows:
        span = decide(signal,row.get("span",""),threshold)
        assert not span or span in text
        correct = not span if row["impossible"] else bool(span) and norm(span) in gold
        original = row.get("span", "")
        baseline = not original if row["impossible"] else bool(original) and norm(original) in gold
        outcomes.append([row["id"],int(row["impossible"]),int(baseline),int(row["refused"]),
                         int(correct),int(not span),int(bool(span) and span in text)])
    return outcomes


def summary(rows):
    return sum(r[4] for r in rows if not r[1]), sum(r[4] for r in rows if r[1]), sum(r[6] for r in rows)



if sys.argv[2]=="calibration":
    for name, rows in trials("calibration"):
        print(name, [(t,summary(evaluate(rows,t))) for t in range(0,10)], flush=True)
else:
    threshold = json.loads((here / "policy.json").read_text())["threshold"]
    if sys.argv[2]=="science":
        science()
    elif sys.argv[2]=="holdout":
        folder = root / "holdout"
        if (folder / "baseline-retrieval.json").exists():
            before, after = [json.loads((folder / name).read_text()) for name in ("baseline-retrieval.json", "retrieval.json")]
            assert before.keys() == after.keys() and len(after) == 250
            with (root / "retrieval.csv").open("w", newline="") as f:
                writer = csv.writer(f,lineterminator="\n")
                writer.writerow(["id","baseline_rank","verified_rank"])
                writer.writerows([key,before[key],after[key]] for key in sorted(after))
        with (root / "verified.csv").open("w", newline="") as f:
            writer = csv.writer(f,lineterminator="\n")
            writer.writerow(["model","id","unanswerable","baseline_correct","baseline_refused","verified_correct","verified_refused","traced"])
            for name, rows in trials("holdout"):
                outcomes = evaluate(rows,threshold)
                writer.writerows([[name]+r for r in outcomes])
                print(name,summary(outcomes),flush=True)
