"""Run only on calibration questions and SciFact train, never production data."""
from pathlib import Path
import json, sys, tarfile, time
sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify import Verifier, Tokenizer, ort

data = Path(".build/921/data")
alt = Path(".build/922/candidates")
pages = [p for a in json.loads((data/"dev-v2.0.json").read_text())["data"] for p in a["paragraphs"]]
questions = {q["id"]:q for p in pages for q in p["qas"]}
rows = json.loads((data/"calibration/qwen3-8b.json").read_text())
with tarfile.open(data/"scifact.tgz") as f:
    docs = {str(d["doc_id"]):d["abstract"] for d in map(json.loads,f.extractfile("data/corpus.jsonl"))}
    train = [c for c in map(json.loads,f.extractfile("data/claims_train.jsonl")) if c["evidence"]][:60]

v = Verifier(".build/921")
def load(name, folder):
    t = Tokenizer.from_file(str(folder/"tokenizer.json"))
    t.enable_truncation(max_length=512)
    o = ort.SessionOptions()
    o.intra_op_num_threads = 3
    v.models[name] = t, ort.InferenceSession(str(folder/"model.onnx"),o,providers=["CPUExecutionProvider"])

for path in [None,alt/"qa"]:
    if path: load("qa",path)
    start = time.monotonic()
    exact = refused = 0
    for r in rows:
        q = questions[r["id"]]
        result = v.span(q["question"],pages[r["index"]]["context"][:1800])
        if result["margin"] < 3: refused += int(r["impossible"])
        else: exact += int(any(a["text"].lower()==result["span"].lower() for a in q["answers"]))
    print("QA",path,exact,refused,time.monotonic()-start,flush=True)

for path in [None,alt/"nli",alt/"sci"]:
    if path: load("nli",path)
    start = time.monotonic()
    correct = 0
    for c in train:
        key, annotations = next(iter(c["evidence"].items()))
        a = annotations[0]
        scores = v.nli(" ".join(docs[key][i] for i in a["sentences"]),c["claim"])
        correct += max(scores,key=scores.get) == ("entailment" if a["label"]=="SUPPORT" else "contradiction")
    print("NLI",path,correct,len(train),time.monotonic()-start,flush=True)

for path in [Path(".build/922/Offline/Ranker"),alt/"rank"]:
    load("rank",path)
    start = time.monotonic()
    wins = 0
    for r in rows[:20]:
        question = questions[r["id"]]["question"]
        idx = r["index"]
        scores = [v.infer("rank",question,pages[i]["context"][:1200])[1][0].item() for i in (idx,idx-1,idx-2)]
        wins += scores[0] > max(scores[1:])
    print("RANK",path,wins,20,time.monotonic()-start,flush=True)
