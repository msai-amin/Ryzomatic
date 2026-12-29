"""Additional regression cases. These reused documents do not qualify as blind data."""
import csv,json,sys,tarfile,zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fit923 import norm
from fit927 import load
from precision927 import decide927
from verify import Verifier

def extra_science(root):
    with tarfile.open(root/"qasper.tgz") as archive:
        papers=json.load(archive.extractfile("qasper-dev-v0.3.json"))
    questions=[]
    for paper in papers.values():
        for item in paper["qas"]:
            a=item["answers"][0]["answer"]
            spans=a.get("extractive_spans",[])
            if len(spans)==1 and a["evidence"]:
                questions.append(("QASPER", item["question_id"],item["question"]," ".join(a["evidence"]),[spans[0]],""))
    with zipfile.ZipFile(root/"sciq.zip") as archive:
        data=json.loads(archive.read("SciQ dataset-2 3/test.json"))
    simple=[("SciQ",str(i),r["question"],r["support"],[r["correct_answer"]],"")
            for i,r in enumerate(data) if r["support"] and r["correct_answer"].lower() in r["support"].lower()]
    return questions[250:300]+simple[250:700]

def extra_qa(ed):
    root=Path(".build/924/data")
    pages=[p for d in load(root/"dev-v2.0.json")["data"] for p in d["paragraphs"]]
    name="llama3.2-1b" if ed=="std" else "qwen3-8b"
    records=load(root/"frozen"/(name+".json"))
    assert [r["id"] for r in records]==load("questions924.json")
    for r in records[:1500]:
        page=pages[r["index"]]
        q=next(q for q in page["qas"] if q["id"]==r["id"])
        yield ("missing" if q["is_impossible"] else "answerable",q["id"],q["question"],
               page["context"],[a["text"] for a in q["answers"]],r.get("span",""))

if __name__=="__main__":
    ed=sys.argv[1]
    v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
    fit=load(f"confidence927-{ed}.json")
    tests=extra_science(Path(".build/921/data"))+list(extra_qa(ed))
    assert len(tests)==len({(t[0],t[1]) for t in tests})==2000
    with open(f"coverage927-{ed}.csv","w",newline="") as stream:
        out=csv.writer(stream,lineterminator="\n")
        out.writerow("group id correct refused trace".split())
        for i,(group,key,q,t,answers,g) in enumerate(tests):
            t=t[:1800]
            d=decide927(v,q[:800],[t],g,fit,academic=[group in ("QASPER","SciQ")])
            a=d["answer"]
            correct=(bool(a) and norm(a) in {norm(s) for s in answers}) if answers else not a
            out.writerow([group,key,int(correct),int(not a),int(bool(a) and a in t)])
            if i%100==99:
                print(ed,i+1,flush=True)
                stream.flush()
