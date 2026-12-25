"""Controlled screening, numeric extraction and scientific negative controls."""
import sys,json,csv,tarfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from precision927 import decide927
from verify import Verifier
from science927 import classify as scientific
ed=sys.argv[1]
v=Verifier(".build/921" if ed=="std" else ".build/922/proModels")
fit=json.loads(Path("confidence927-"+ed+".json").read_text())
with open("controls927-"+ed+".csv","w",newline="") as f:
    out=csv.writer(f,lineterminator="\n")
    out.writerow(["task","id","correct"])
    for i in range(750):
        y=1800+i
        source=f"Alice hired Bob in {y}. The sample weighed {i+2} mg. The survey measured an association."
        if i<300:
            for kind,query in [("date",f"Who was hired in {y+1}?"),("units",f"Who weighed {i+2} kg?"),
                           ("scope",f"Did every sample weigh {i+2} mg?"),
                           ("negative",f"Who was not hired in {y}?"),
                           ("relationship",f"Bob hired Alice in {y} for what role?")]:
                out.writerow([kind,i,int(not decide927(v,query,[source],"",fit)["answer"])])
        books,hashes=["1","2"],["one","two"]
        texts=[source,"Alice hired Bob in "+str(y)+". Other source."]
        q=f"Bob hired Alice in {y}?"
        fix=decide927(v,q,texts,"",fit,books,hashes)
        bad=decide927(v,q,[source,texts[1].replace(str(y),str(y+1))],"",fit,books,hashes)
        out.writerow(["correction",i,int(fix["category"]=="Corrected" and fix["answer"]==f"Alice hired Bob in {y}")])
        out.writerow(["conflicting-proof",i,int(not bad["answer"])])
        for kind,query,context,gold in [
            ("quantity","How many participants were enrolled?",f"The trial enrolled {i+56} participants.",str(i+56)),
            ("statistic","What was the reported p-value?",f"The reported p-value was 0.{i+101}.",f"0.{i+101}")]:
            if i>=375: continue
            d=decide927(v,query,[context],"",fit)
            out.writerow([kind,i,int(d["answer"].strip(". ")==gold)])
        papers=[f"The eastern site enrolled {i+3} people.",f"The western site enrolled {i+8} people."]
        result=decide927(v,"How many people did the western site enroll?",papers,"",fit)
        out.writerow(["two-sources",i,int(result["index"]==1 and result["answer"]==str(i+8))])
    weights=json.loads(Path("science927.json").read_text())
    with tarfile.open(".build/921/data/scifact.tgz") as archive:
        docs={str(d["doc_id"]):d["abstract"] for d in map(json.loads,archive.extractfile("data/corpus.jsonl"))}
        claims=list(map(json.loads,archive.extractfile("data/claims_dev.jsonl")))
    keys=sorted(docs)
    for i in range(312):
        c=claims[i%len(claims)]
        key=keys[i]
        if int(key) in c["cited_doc_ids"]: key=keys[i+500]
        scores=scientific(v,c["claim"]," ".join(docs[key])[:1800],weights)
        out.writerow(["mismatched-proof",i,int(max(scores,key=scores.get)=="neutral")])
