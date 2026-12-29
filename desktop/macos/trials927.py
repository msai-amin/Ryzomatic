"""Paired development comparison with cached proposals and reader logits, live NLI."""
import csv,json,sys,statistics
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit927 import history,load
from fit923 import norm
from precision927 import decide927
from verify import Verifier

ed=sys.argv[1]
fit=load(f"confidence927-{ed}.json")
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
models=["llama3.2-1b","qwen3-8b","qwen3-14b"]
rows={name:[r for r in history(ed,name) if r["group"]%5<2] for name in models}
n=len(rows[models[0]])
if n<1000 or any(len(r)!=n for r in rows.values()): raise ValueError("Incomplete matched development proposals")
metrics={m:[] for m in models}
for i,group in enumerate(zip(*rows.values(),strict=True)):
    if len({r["key"] for r in group})!=1: raise ValueError("Different development prompts")
    for name,r in zip(models,group):
        d=decide927(v,r["q"],[r["context"]],r["proposal"],fit,reader=r["reader"])
        a=d["answer"]
        if a and a not in r["context"]: raise ValueError("Untraced answer")
        metrics[name].append((bool(r["gold"]),bool(a) and norm(a) in {norm(x) for x in r["gold"]},not a))
    if (i+1)%200==0: print(ed,i+1,flush=True)
with open(f"trials927-{ed}.csv","w",newline="") as f:
    out=csv.writer(f,lineterminator="\n")
    out.writerow("reader generator answerable exact missing refused attempted reader_seconds generator_seconds generator_p95 peak_reader_bytes model_bytes".split())
    for name,results in metrics.items():
        yes=sum(p for p,_,_ in results)
        exact=sum(c for _,c,_ in results)
        refusals=sum(not p and r for p,_,r in results)
        attempted=sum(p and not r for p,_,r in results)
        times=sorted(r["seconds"] for r in rows[name])
        family,size=name.split("-")
        base=Path(".build/927/data/Server/pro-a3de86cd1c13/manifests/registry.ollama.ai/library")
        manifest=load(base/family/size)
        row=[ed,name,yes,exact,n-yes,refusals,attempted,round(statistics.median(r["elapsed"] for r in rows[name]),4),
             round(statistics.median(times),4),round(times[int(.95*n)],4),max(r["peak"] for r in rows[name]),
             sum(layer["size"] for layer in manifest["layers"])]
        print(row)
        out.writerow(row)
