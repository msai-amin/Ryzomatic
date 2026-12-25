import sys,time,json,tarfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify import Verifier,ort
from evidence923 import scientific

with tarfile.open(".build/921/data/scifact.tgz") as f:
    docs={str(d["doc_id"]):d["abstract"] for d in map(json.loads,f.extractfile("data/corpus.jsonl"))}
    rows=[]
    for line in f.extractfile("data/claims_dev.jsonl"):
        c=json.loads(line)
        if not c["evidence"]: continue
        key,annotations=next(iter(c["evidence"].items()))
        a=annotations[0]
        rows.append((" ".join(docs[key][i] for i in a["sentences"]),c["claim"],
                     "entailment" if a["label"]=="SUPPORT" else "contradiction"))
weights=json.loads(Path("science-weights.json").read_text())
for path in [Path(".build/921"),Path(".build/924/minilm")]:
    v=Verifier(path)
    for provider in ["CPUExecutionProvider","CoreMLExecutionProvider"]:
        options=ort.SessionOptions()
        options.intra_op_num_threads=2
        options.log_severity_level=3
        n=20 if provider.startswith("Core") else len(rows)
        start=time.monotonic()
        v.models["nli"]=(v.models["nli"][0],ort.InferenceSession(str(path/"nli/model.onnx"),options,
                            providers=list(dict.fromkeys([provider,"CPUExecutionProvider"]))))
        load=time.monotonic()-start
        start=time.monotonic()
        correct=0
        for i,(proof,claim,target) in enumerate(rows[:n]):
            scores=v.nli(proof,claim)
            correct+=max(scores,key=scores.get)==target
            if i==19 or i==n-1: print(path,provider,i+1,correct,load,time.monotonic()-start,flush=True)
