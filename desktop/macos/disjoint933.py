"""General reader validation on complete DuoRC ParaphraseRC test plots."""
import hashlib
import json
import re
import sys
import tarfile
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import academic933 as academic
import benchmark927
import candidate933
import document933
import holdout933

SOURCE = "https://raw.githubusercontent.com/duorc/duorc/f8520942ea5e98e135e1eae0f6851db86d3407d9/dataset/ParaphraseRC_test.json"
SHA = "98e471e3b8203664b1656f19fd22d50c3e8ec4e84792846ccf1ccbf0c1298799"


def key(s):
    return " ".join(re.findall(r"\w+",s.replace("_"," ").casefold()))


def exclusions():
    base = Path(".build/921/data")
    questions,docs = benchmark927.development()
    titles = {key(a["title"]) for a in json.loads((base/"dev-v2.0.json").read_text())["data"]}
    with tarfile.open(base/"scifact.tgz") as archive:
        titles.update(key(json.loads(line)["title"]) for line in archive.extractfile("data/corpus.jsonl"))
    for split in ("train","dev","test"):
        path = academic.ARCHIVE if split=="test" else base/"qasper.tgz"
        for paper in academic.papers(path,split).values():
            titles.add(key(paper["title"]))
            questions.update(item["question"] for item in paper["qas"])
            for section in paper["full_text"]:
                for p in section["paragraphs"]:
                    docs.add(benchmark927.digest(benchmark927.normalized(p[:1800]).encode()))
    return titles,{key(q) for q in questions},docs


def select(data,titles,questions,docs):
    seen_ids,seen_plots,seen_questions = set(),set(),set()
    for doc in data:
        plot = doc["plot"]
        title = key(doc["title"])
        digest = benchmark927.digest(benchmark927.normalized(plot).encode())
        if (not title or title in titles or not plot.strip() or len(plot)>1800
                or digest in docs or doc["id"] in seen_ids or key(plot) in seen_plots):
            continue
        seen_ids.add(doc["id"])
        seen_plots.add(key(plot))
        titles.add(title)
        labels = set()
        for q in sorted(doc["qa"],key=lambda item: hashlib.sha256(item["id"].encode()).digest()):
            missing = q["no_answer"]
            query = key(q["question"])
            if (missing in labels or not query or len(q["question"])>800 or query in questions
                    or q["id"] in seen_questions):
                continue
            if missing!=bool(not q["answers"]):
                raise ValueError("Inconsistent annotations")
            answers = [dict(text=a) for a in q["answers"] if a.strip() and a in plot]
            if not missing and not answers:
                continue
            labels.add(missing)
            questions.add(query)
            seen_questions.add(q["id"])
            yield dict(id=q["id"],question=q["question"],answers=answers),plot,doc["title"]


def sample():
    raw = Path(".build/933/duorc-test.json").read_bytes()
    if hashlib.sha256(raw).hexdigest()!=SHA:
        raise ValueError("Unexpected DuoRC archive")
    cases = list(select(json.loads(raw),*exclusions()))
    fingerprint = hashlib.sha256(json.dumps(cases,sort_keys=True).encode()).hexdigest()
    if fingerprint!="66dcb71323533874f5f7de89fd5da80b5568be3db15d141a609098526a68574d":
        raise ValueError("Document holdout membership or content changed")
    print("documents",len({key(t) for _,_,t in cases}),"questions",len(cases),
          "answerable",sum(bool(q["answers"]) for q,_,_ in cases),flush=True)
    return cases


if __name__=="__main__":
    passed = holdout933.evaluate(sample(),(candidate933,document933))
    sys.exit(0 if passed else 1)
