"""Article-cluster bootstrap: paired percentage-point differences, not new labels."""
import csv,json,random,sys
from pathlib import Path

previews = {"928d": "928c", "928c": "928b", "928b": "928"}
run = next((name for name in previews if "--"+name in sys.argv), "927")
comparisons = (previews[run],) if run in previews else ("923","924","925","926")
ids=json.loads(Path("questions926.json").read_text())
docs=json.loads(Path(".build/926/data/dev-v2.0.json").read_text())["data"]
assignment={q["id"]:i for i,doc in enumerate(docs) for p in doc["paragraphs"] for q in p["qas"]}
with open(f"intervals{run}.csv","w",newline="") as f:
    out=csv.writer(f,lineterminator="\n")
    out.writerow(["edition","metric","baseline","documents","delta_pp","lower95_pp","upper95_pp"])
    for ed in ("std","pro"):
        with open(f"results{run}-{ed}.csv") as source:
            rows=list(csv.DictReader(source))
        if [row["id"] for row in rows]!=ids: raise ValueError("Incomplete pairing")
        for field,subset in [("exact",rows[:1500]),("refused",rows[1500:])]:
            for baseline in comparisons:
                counts={}
                for r in subset:
                    pair=counts.setdefault(assignment[r["id"]],[0,0])
                    pair[0]+=int(r[field])-int(r[field+baseline])
                    pair[1]+=1
                def rate(pairs):
                    return 100*sum(x for x,_ in pairs)/sum(n for _,n in pairs)
                pairs=list(counts.values())
                rng=random.Random(927)
                samples=sorted(rate(rng.choices(pairs,k=len(pairs))) for _ in range(5000))
                out.writerow([ed,field,baseline,len(pairs),round(rate(pairs),3),
                              round(samples[125],3),round(samples[4874],3)])
