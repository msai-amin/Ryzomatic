"""Score document-assisted drafts separately from independent optical proof."""

from collections import Counter
import json
import re

from coarse_gate import coarse_trials
from paired_gate import score
from paired_refine import challenge
from paired_witness import observations
from primary_register import OUT, SHA, register
from source_reread import reread


def propose(old,value):
    # Never transfer a prefix, separator, sign or multiple new digits.
    if (re.fullmatch(r"[0-9]{4}\.[0-9]{3}",old or "")
            and re.fullmatch(r"[0-9]{4}\.[0-9]{3}",value or "")
            and old[:5]==value[:5] and sum(a!=b for a,b in zip(old,value))==1):
        return value
    return old


def match(slot,boxes):
    x,t,z,b = slot["box"]
    hits = [box for box in boxes
            if abs((box[0]+box[2])*811/2201-(x+z))<=3
            and abs((box[1]+box[3])*957/2599-(t+b))<=3]
    if len(hits)!=1:
        raise ValueError("Ambiguous or missing primary crop")
    return hits[0]


def combine(data,cells,prior,witness):
    crops = {tuple(c["box"]):c for c in cells}
    old = {tuple(d["box"]):d["proposal"] for p in prior["pairs"] for d in p["withheld"]}
    if (not prior["review_only"] or prior["source"]!=SHA or len(crops)!=len(cells)
            or witness.keys()!=crops.keys() or len(old)!=44):
        raise ValueError("Changed primary comparator")
    remaining = set(crops)
    views = iter(data["views"])
    records = []
    for index,s in enumerate(data["slots"]):
        if divmod(index,3)!=(s["row"],s["column"]):
            raise ValueError("Displaced position")
        record = dict(row=s["row"],column=s["column"],registered=s["value"])
        if s["kind"]=="body":
            key = match(s,crops)
            remaining.remove(key)
            c = crops[key]
            v = next(views)
            if any(s[k]!=v[k] for k in ("pixels","box","row","column")):
                raise ValueError("Displaced optical pass")
            # Apply the unchanged optical test without access to any
            # suggestions, embedded text or comparison transcript.
            evidence = challenge(c,dict(v,mark=witness[key]["mark"]))
            baseline = c["literal"] if c["supported"] else old.pop(key)
            new = baseline if c["supported"] else propose(baseline,s["value"])
            record.update(box=list(key),prior=baseline,proposal=new,
                          evidence=evidence,supported=c["supported"])
        records.append(record)
    if len(records)!=66 or remaining or old or next(views,None) is not None:
        raise ValueError("Unaccounted primary evidence")
    return records


def evaluate(records,result):
    totals = Counter()
    pairs = []
    for r,s in zip(records,result["slots"],strict=True):
        if (r["row"],r["column"])!=(s["row"],s["column"]):
            raise ValueError("Changed slot order")
        value = s["expected"]
        if "box" in r:
            c, = s["cells"]
            if r["box"]!=c["box"] or r["supported"]!=(s["result"]=="correct"):
                raise ValueError("Moved cell or changed support")
            ev = r["evidence"]
            totals["vision_any"] += value in ev["vision"]
            totals["vision_both"] += ev["vision"]==[value]*2
            totals["words_any"] += value in ev["words"]
            totals["optical_approved"] += bool(ev["approved"])
            if not r["supported"]:
                totals["previous"] += r["prior"]==value
                totals["assisted"] += r["proposal"]==value
                totals["lost"] += r["prior"]==value and r["proposal"]!=value
        elif s["result"]!="blank" or s["cells"]:
            raise ValueError("Leader contradicts primary placement")
        totals["registered"] += r["registered"]==value
        r["exact"] = r.get("proposal","-")==value
    for i,p in enumerate(result["pairs"]):
        group = records[6*i:6*i+6]
        if p["start"]!=2*i or len(group)!=6:
            raise ValueError("Incomplete weighing")
        pairs.append(dict(placed=p["placed"],verified=p["exact"],
                          assisted=p["placed"] and all(r["exact"] for r in group)))
    return dict(review_only=True,source=SHA,counts=totals,pairs=pairs,records=records)


def sheet(report):
    lines = ["# Primary Table 24: document-assisted review","",
             "Page 25. Each numeric cell shows the image draft followed by the registered",
             "PDF text if different. Neither a match nor a correction verifies the pixels.","",
             "| Pair | Row | Bottle 3 | Bottle 6 | Bottle 25 | Assisted pair | Pixel verified |",
             "| --- | --- | --- | --- | --- | --- | --- |"]
    for i in range(22):
        pair = report["pairs"][i//2]
        values = []
        for r in report["records"][3*i:3*i+3]:
            v = r["registered"]
            values.append(v if r.get("prior",v)==v else r["prior"]+" -> "+v)
        row = [str(i//2+1),str(i+1),*values,*("yes" if pair[k] else "no"
                                               for k in ("assisted","verified"))]
        lines.append("| "+" | ".join(row)+" |")
    return "\n".join(lines)+"\n"


def main():
    data = register()
    paper,_,png,size,_,before = next(t for t in coarse_trials()
                                      if t[0]["sha256"]==SHA and t[1]=="real")
    cells = reread(paper,png,before,False)
    prior = json.loads((OUT/"challenge.json").read_bytes())
    records = combine(data,cells,prior,observations())
    # Only after the independent pass and proposals are fixed, score them.
    report = evaluate(records,score(paper,size,before,cells))
    (OUT/"primary-pairs.json").write_text(json.dumps(report,allow_nan=False,indent=2)+"\n")
    (OUT/"primary-pairs.md").write_text(sheet(report))
    pairs = report["pairs"]
    print(report["counts"],"pairs (placed, assisted, pixel verified)",
          *(sum(p[k] for p in pairs) for k in ("placed","assisted","verified")))
    if (len(pairs)!=11 or report["counts"]["lost"] or report["counts"]["registered"]!=66
            or not all(p["assisted"] and p["verified"] for p in pairs)):
        raise SystemExit("Incomplete registration, draft or pixel verification")


if __name__=="__main__":
    main()
