"""Primary-only review ranking. Neither neighbors nor proposals verify cells."""

from collections import Counter
import json
import re

import cv2
import numpy as np
from PIL import Image

from coarse_gate import coarse_trials
from decimal_ocr import number
from lattice_review import draft, rank, strips
from native_cells import optical
from paired_gate import digest, score
from paired_witness import RECORD, SCAN, observations
from scan_restore import line_text
from source_reread import OUT, decision, detail, reread


def descriptor(group):
    x,y,w,h = cv2.boundingRect((group<145).astype(np.uint8))
    if not w or not h:
        raise ValueError("Missing digit ink")
    resized = cv2.resize(group[y:y+h,x:x+w],(52,24),interpolation=cv2.INTER_LINEAR)
    return (255-resized).astype(np.float32)


def neighbors(target,bank):
    # Match only the integer strip. No column, expected magnitude or
    # row trend is used. Permit one vote per other two-line weighing.
    query = np.pad(target["ink"],((4,4),(7,7)))
    best = {}
    for r in bank:
        pair = r["row"]//2
        if (target["grid"]!=r["grid"] or abs(r["row"]-target["row"])<=1
                or not re.fullmatch(r"[0-9]+\.[0-9]+",r["old"] or "")):
            continue
        sim = float(cv2.matchTemplate(query,r["ink"],cv2.TM_CCORR_NORMED).max())
        if sim<.85 or (pair in best and best[pair]["similarity"]>=sim):
            continue
        best[pair] = dict(row=r["row"],box=r["box"],similarity=sim,
                          prefix=r["old"].split(".")[0])
    return sorted(best.values(),key=lambda v:-v["similarity"])[:5]


def revise(old,c,peers,left,right):
    votes = Counter(v["prefix"] for v in peers)
    if not votes or not old:
        return old
    prefix,n = votes.most_common(1)[0]
    if n<4 or len(prefix)>len(left):
        return old
    # The current pixels must support every proposed integer digit.
    local = all(left[i,int(ch)]>=.15 for i,ch in enumerate(prefix))
    counts = Counter(t for t in right if re.fullmatch("[0-9]+",t))
    if not counts or len(right)!=4:
        return old
    if re.fullmatch("[0-9]+",old):
        # A merged line needs a second, intact decimal line and a
        # supermajority on the fraction. Never convert an explicit comma.
        suffix,frequency = counts.most_common(1)[0]
        if (local and frequency>=3 and re.fullmatch(r"[0-9]+\."+suffix,c.get("probe") or "")):
            return prefix+"."+suffix
    if not re.fullmatch(r"[0-9]+\.[0-9]+",old):
        return old
    a,b = old.split(".")
    if a!=prefix:
        if local and len(a)==len(prefix) and sum(x!=y for x,y in zip(a,prefix))==1:
            return prefix+"."+b
        return old
    # A different fraction requires direct votes from this crop only.
    intact = (c.get("probe"),c.get("figure_line"),c.get("coarse",{}).get("text"))
    supported = [t for t,k in counts.items() if k>=2 and k+sum(
        bool(re.fullmatch(r"[0-9]+\."+t,v or "")) for v in intact)>=4]
    return a+"."+supported[0] if len(supported)==1 else old


def read(image,large,cells):
    import torch
    import figure_styles
    import lattice_digits
    from synthetic_digits import load, normalize

    models = [lattice_digits.reader(),figure_styles.reader(False),load("groups"),
              lattice_digits.reader(rough=True)]
    sx,sy = large.width/image.width,large.height/image.height
    bank,tiles = [],[]
    for c in cells:
        box = c.get("local_box",c["box"])
        rect = [round(v*s) for v,s in zip(box,(sx,sy,sx,sy),strict=True)]
        pair = strips(np.asarray(image.crop(box)),np.asarray(large.crop(rect)))
        if not pair:
            raise ValueError("Missing measured point or native grid")
        bank.append(dict(grid=c["grid"],row=c["row"],box=c["box"],ink=descriptor(pair[0])))
        tiles.extend(normalize(255-g,60) for g in pair)
    with torch.inference_mode():
        tensor = torch.from_numpy(np.stack(tiles)).unsqueeze(1).float()/255
        probs = torch.stack([model(tensor).softmax(-1) for model in models]).numpy()
    for i,(c,r) in enumerate(zip(cells,bank,strict=True)):
        groups = [["".join("0123456789 "[j] for j in group).rstrip() for group in model]
                  for model in probs[:,2*i:2*i+2].argmax(-1)]
        old = c["literal"] if c["supported"] else rank(
            c.get("figure_line"),draft(c,groups[:3]),groups[:3])
        r.update(old=old,groups=groups)
    result = {}
    for i,(c,r) in enumerate(zip(cells,bank,strict=True)):
        if c["supported"]:
            continue
        peers = neighbors(r,bank)
        left = probs[:,2*i].mean(0)
        proposed = revise(r["old"],c,peers,left,[g[1] for g in r["groups"]])
        result[tuple(r["box"])] = dict(previous=r["old"],proposal=proposed,peers=peers,
                                      groups=r["groups"],prefix_scores=left.tolist())
    return result


def challenge(c,record):
    # The gate sees only pre-existing evidence and intact optical reads.
    # Never supply a draft as the cell's probe, agreement or literal.
    approved = decision(c,record)
    return dict(approved=approved,mark=record["mark"],
                vision=[number(line_text(v)) for v in record["vision"]],
                words=[number(optical(v)) for v in record["words"]])


def review(result,proposals,evidence,prior,prior_field="ranked"):
    old = {tuple(v["box"]):v[prior_field] for p in prior["pairs"] for v in p["withheld"]}
    if proposals.keys()!=old.keys():
        raise ValueError("Changed review coverage")
    counts = Counter()
    pairs = []
    for p in result["pairs"]:
        entries = []
        for s in result["slots"]:
            if s["row"] not in (p["start"],p["start"]+1) or s["result"] in ("correct","blank"):
                continue
            c, = s["cells"]
            key = tuple(c["box"])
            entry = dict(proposals[key],row=s["row"],column=s["column"],box=c["box"],
                         evidence=evidence[key])
            if old[key]!=entry["previous"]:
                raise ValueError("Prior draft changed")
            entries.append(entry)
            for field in ("previous","proposal"):
                entry[field+"_exact"] = entry[field]==s["expected"]
                counts[field] += entry[field+"_exact"]
            counts["lost"] += entry["previous_exact"] and not entry["proposal_exact"]
            counts["optical"] += bool(entry["evidence"]["approved"])
            for method in ("vision","words"):
                counts["both_"+method] += bool(entry["proposal"] and
                    entry["evidence"][method]==[entry["proposal"]]*2)
        pairs.append(dict(start=p["start"],placed=p["placed"],verified=p["exact"],
                          complete_draft=p["placed"] and all(d["proposal_exact"] for d in entries),
                          withheld=entries))
    if sum(len(p["withheld"]) for p in pairs)!=len(old):
        raise ValueError("Incomplete paired audit")
    return dict(counts=counts,pairs=pairs)


def sheet(report):
    lines = ["# Table 24: primary scan review","",
             "Page 25, V48.N01.A01.pdf. Rows and columns are one-based.",
             "Drafts only. Prior verified cells and printed dashes are omitted.",
             "Exact means a match after scoring, not optical verification.","",
             "| Pair | Row | Bottle | Prior | Proposed | Exact | Point check | Vision matches | Tesseract matches |",
             "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"]
    for pair in report["pairs"]:
        for entry in pair["withheld"]:
            e = entry["evidence"]
            v = entry["proposal"]
            row = [pair["start"]//2+1,entry["row"]+1,(3,6,25)[entry["column"]],
                   entry["previous"],v,"yes" if entry["proposal_exact"] else "no",e["mark"]]
            row.extend(f"{e[k].count(v) if v else 0}/2" for k in ("vision","words"))
            lines.append("| "+" | ".join(str(s or "?") for s in row)+" |")
    return "\n".join(lines)+"\n"


def probe():
    import torch
    torch.set_num_threads(3)
    witnesses = observations()
    paper,_,png,size,_,before = next(
        trial for trial in coarse_trials() if trial[1]=="real" and trial[2].stem=="scan-"+SCAN+"-flat")
    cells = reread(paper,png,before,False)
    if len(cells)!=len(witnesses) or {tuple(c["box"]) for c in cells}!=witnesses.keys():
        raise ValueError("Misaligned witness crops")
    evidence = {tuple(c["box"]):challenge(c,witnesses[tuple(c["box"])]) for c in cells}
    large = detail(paper,OUT/(png.stem+"-detail.png"),False)
    image = Image.open(png).convert("L")
    proposals = read(image,large,cells)
    return paper,png,size,before,cells,evidence,proposals,image,large


def main():
    from synthetic_digits import WEIGHTS
    paper,png,size,before,cells,evidence,proposals,_,_ = probe()
    # Frozen scores and references join only after both passes finish.
    earlier = json.loads((OUT/"lattice-review.json").read_bytes())
    if not earlier["review_only"] or any(
            digest(WEIGHTS/(n+".pt"))!=sha for n,sha in earlier["weights"].items()):
        raise ValueError("Changed baseline readers")
    prior, = [r for r in earlier["reports"] if r["source"]==paper["sha256"]]
    if prior["png"]!=digest(png) or prior["fine"]!=digest(OUT/(png.stem+"-detail.png")):
        raise ValueError("Changed draft raster")
    report = review(score(paper,size,before,cells),proposals,evidence,prior)
    report.update(source=paper["sha256"],witness=digest(RECORD),review_only=True,
                  weights={n:digest(WEIGHTS/(n+".pt")) for n in (*earlier["weights"],"rough")})
    (OUT/"paired-review.json").write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
    (OUT/"paired-review.md").write_text(sheet(report))
    print(report["counts"],"pairs (placed, draft, verified)",
          *(sum(p[k] for p in report["pairs"]) for k in ("placed","complete_draft","verified")))
    if (report["counts"]["lost"] or len(report["pairs"])!=11 or
            not all(p["verified"] for p in report["pairs"])):
        raise SystemExit("Incomplete paired verification or lost drafts")


if __name__=="__main__":
    main()
