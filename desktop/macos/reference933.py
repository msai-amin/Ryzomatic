"""Frozen draft-assisted holdout, unused questions on shared articles."""
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from blind933 import local_model,ROOT
import holdout933
import anchor933
import consistency933

FROZEN = ("43e1d80f92a97e4eb6936c13b6b27114a0f031d8dd4745fc2b99c1bd21009530",
          "26386a61f1c6fa0d61495ae8ed6076cf89bb7a88b1a06442299418cf0be6ae22",
          "456b82997d65991372f747b90714859f9a502db49e35c2fa75ce8d487ac41d8d",
          "d0ae5acd66a131a60ec39c2acf256f945450020d1e674244a17b4922976ba5ce")


def cache(batch):
    return ROOT/("reference-drafts.json","reference-validation.json","reference-final.json",
                 "reference-boundary.json")[batch]


def sample(batch=0):
    counts = [0,0]
    start,end = ((0,32),(32,96),(96,200),(0,100))[batch]
    for item in holdout933.sample(4 if batch==3 else 3):
        label = int(item[0]["is_impossible"])
        if start<=counts[label]<end:
            yield item
        counts[label]+=1
    if min(counts)<end:
        raise ValueError("Incomplete validation set")


def collect(batch):
    system = Path("Academic.swift").read_text().split('let system = """',1)[1].split('"""',1)[0]
    system = "\n".join(s.strip() for s in system.strip().splitlines())
    cases = list(sample(batch))
    drafts = {}
    with local_model("qwen3:8b") as (client,base,model):
        for q,t,_ in cases:
            user = f"Passages:\n{t}\nQuestion: {q['question'][:800]}\nExact span or NONE:"
            payload = dict(model=model["name"],stream=False,think=False,
                           messages=[dict(role="system",content=system),dict(role="user",content=user)],
                           options=dict(num_ctx=8192,num_predict=96,temperature=0,seed=42))
            with client.open(base+"chat",json.dumps(payload).encode(),timeout=120) as result:
                answer = json.load(result)["message"]["content"].strip()
            literal = answer.upper()!="NONE" and answer in t and any(c.isalnum() for c in answer)
            drafts[q["id"]] = answer if literal else ""
            if len(drafts)%16==0:
                print(len(drafts),flush=True)
    with cache(batch).open("x") as out:
        json.dump(dict(model=model["digest"],drafts=drafts),out)


if __name__=="__main__":
    batch = 3 if "--boundary" in sys.argv else 2 if "--final" in sys.argv else int("--validation" in sys.argv)
    if "--reader-check" in sys.argv or "--external" in sys.argv:
        import guard933,aligned933,constituent933,disjoint933
        cases = disjoint933.sample() if "--external" in sys.argv else holdout933.sample(6)
        passed = holdout933.evaluate(cases,(guard933,aligned933,constituent933))
        sys.exit(0 if passed else 1)
    if "collect" in sys.argv:
        collect(batch)
    else:
        cases = list(sample(batch))
        raw = cache(batch).read_bytes()
        if hashlib.sha256(raw).hexdigest()!=FROZEN[batch]:
            raise ValueError("Changed local draft snapshot")
        drafts = json.loads(raw)["drafts"]
        if [q["id"] for q,_,_ in cases]!=list(drafts) or any(drafts[q["id"]] not in t for q,t,_ in cases):
            raise ValueError("Mismatched drafts")
        trial = consistency933
        if "--guard" in sys.argv:
            import guard933
            trial = guard933
        if "--focus" in sys.argv:
            import focus933
            trial = focus933
        baseline = anchor933
        if "--rescore" in sys.argv:
            import boundary933,guard933
            baseline,trial = guard933,boundary933
        if "--aligned" in sys.argv:
            import aligned933,guard933
            baseline,trial = guard933,aligned933
        if "--constituent" in sys.argv:
            import constituent933,guard933
            baseline,trial = guard933,constituent933
        trials = (baseline,trial)
        if "--paired" in sys.argv:
            import guard933,aligned933,constituent933
            trials = (guard933,aligned933,constituent933)
        passed = holdout933.evaluate(cases,trials,drafts=drafts)
        sys.exit(0 if passed else 1)
