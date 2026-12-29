"""Drafts only: recover the native bit grid before splitting numeral groups."""

from collections import Counter
import json
import re

import numpy as np
from PIL import Image

from coarse_gate import coarse_trials
from figure_evidence import alternative_point
from figure_gate import verify_retained
from local_digits import descender, period
from paired_gate import digest, score
from source_reread import OUT, detail, reread


def centers(raster):
    # Transitions reveal the native sampling interval even if adjacent
    # detector pixels were equal. The first and last runs can be clipped.
    edges = np.flatnonzero((raster[1:]!=raster[:-1]).any(1))+1
    if len(edges)<4:
        return
    widths = np.diff(edges)
    pitch = float(np.median(widths))
    if pitch<3 or np.any(abs(widths-np.rint(widths/pitch)*pitch)>.25*pitch):
        return
    indices = []
    for start,end in zip([0,*edges],[*edges,len(raster)],strict=True):
        n = max(1,round((end-start)/pitch))
        indices.extend(int(start+(j+.5)*(end-start)/n) for j in range(n))
    return pitch,indices


def strips(low,fine):
    point = period(low) or alternative_point(low)
    if not point or descender(low,point) or len(np.unique(fine))!=2:
        return
    rows,cols = centers(fine),centers(fine.T)
    if not rows or not cols or abs(rows[0]-cols[0])>1:
        return
    x = np.array(cols[1])
    grid = fine[rows[1]][:,x]
    l,r = np.array(point)*fine.shape[1]/low.shape[1]
    if not (grid[:,(x>=l)&(x<=r)]<145).any():
        return
    parts = grid[:,x<l],grid[:,x>r]
    if all((p<145).any() for p in parts):
        return parts


def draft(cell,groups):
    # No cross-cell borrowing, imputation of missing digits or vote for
    # punctuation by a digits-only model. Abstain on tied numeral groups.
    readings = [v.split(".") for v in (cell.get("probe"),cell.get("figure_line"))
                if v and re.fullmatch(r"[0-9]+\.[0-9]+",v)]
    if not readings:
        return
    readings.extend(pair for pair in groups if all(re.fullmatch("[0-9]+",s) for s in pair))
    parts = []
    for values in zip(*readings,strict=True):
        top = Counter(values).most_common(2)
        if top[0][1]<2 or (len(top)==2 and top[0][1]==top[1][1]):
            return
        parts.append(top[0][0])
    return ".".join(parts)


def rank(line,proposal,groups):
    # Never silently replace a sign, a comma, or both sides of a number.
    if not proposal or not line or not re.fullmatch(r"[0-9]+\.[0-9]+",line):
        return line
    if (sum(".".join(pair)==proposal for pair in groups)>=2
            and any(a==b for a,b in zip(line.split("."),proposal.split("."),strict=True))):
        return proposal
    return line


def propose(image,large,cells,readers):
    from synthetic_digits import decode

    sx,sy = large.width/image.width,large.height/image.height
    if abs(sx-sy)>.01 or not 2.9<sx<3.1:
        raise ValueError("Incompatible page extents")
    items,tiles = [],[]
    for cell in cells:
        if cell["supported"]:
            continue
        box = cell.get("local_box",cell["box"])
        rect = [round(x*scale) for x,scale in zip(box,(sx,sy,sx,sy),strict=True)]
        pair = strips(np.asarray(image.crop(box)),np.asarray(large.crop(rect)))
        if pair:
            tiles.extend(pair)
            items.append(cell)
    predictions = [decode(m,tiles,True) for m in readers]
    output = {}
    for i,c in enumerate(items):
        groups = [[v["text"] for v in batch[2*i:2*i+2]] for batch in predictions]
        key = tuple(c["box"])
        if key in output:
            raise ValueError("Duplicate draft position")
        output[key] = dict(groups=groups,draft=draft(c,groups))
    return output


def summarize(report,output):
    counts = Counter()
    pairs = []
    for pair in report["pairs"]:
        slots = [s for s in report["slots"] if pair["start"]<=s["row"]<=pair["start"]+1]
        exact = dict(figure=pair["placed"],draft=pair["placed"],ranked=pair["placed"])
        entries = []
        for s in slots:
            if s["result"] in ("blank","correct"):
                continue
            if len(s["cells"])!=1:
                raise ValueError("Expected one cell per withheld reading")
            c, = s["cells"]
            entry = dict(row=s["row"],column=s["column"],box=c["box"],
                         figure=c.get("figure_line"),**output.get(tuple(c["box"]),{}))
            entry["ranked"] = rank(entry["figure"],entry.get("draft"),entry.get("groups",[]))
            if entry["figure"]==s["expected"] and entry["ranked"]!=entry["figure"]:
                counts["lost_figure"] += 1
            entries.append(entry)
            for name in exact:
                text = entry.get(name)
                good = text==s["expected"]
                exact[name] &= good
                counts[name+("_exact" if good else "_wrong" if text else "_missing")] += 1
        pairs.append(dict(start=pair["start"],verified=pair["exact"],
                          proposal_exact=exact,withheld=entries))
    return dict(counts=counts,pairs=pairs)


def main():
    import torch
    import figure_styles
    import lattice_digits
    from synthetic_digits import WEIGHTS, load

    torch.set_num_threads(3)
    readers = [lattice_digits.reader(),figure_styles.reader(False),load("groups")]
    previous = json.loads((OUT/"checkpoint.json").read_bytes())["pages"]
    reports = []
    for trial,prior in zip(coarse_trials(),previous,strict=True):
        paper,mode,png,size,_,before = trial
        if prior["source"]!=paper["sha256"] or prior["mode"]!=mode:
            raise ValueError("Changed page order")
        active = mode=="real" and paper.get("pair_starts")
        cells = reread(paper,png,before,False) if active else before
        output = {}
        if active:
            path = OUT/(png.stem+"-detail.png")
            output = propose(Image.open(png).convert("L"),detail(paper,path,False),cells,readers)
        # Compare to the persisted checkpoint in its JSON representation
        # (in-memory offsets are tuples, persisted offsets are lists).
        result = json.loads(json.dumps(score(paper,size,before,cells),allow_nan=False))
        verify_retained(prior,result)
        for name in ("slots","pairs","offsets","counts"):
            if prior[name]!=result[name]:
                raise ValueError("Verified results changed: "+name)
        if not active:
            continue
        report = summarize(result,output)
        report.update(source=paper["sha256"],png=digest(png),fine=digest(path),eligible=len(output))
        reports.append(report)
        print(png.stem,len(output),report["counts"],"complete pairs (verified, figure, draft, ranked)",
              sum(p["verified"] for p in report["pairs"]),
              *(sum(p["proposal_exact"][n] for p in report["pairs"])
                for n in ("figure","draft","ranked")))
    if not reports or not any(r["eligible"] for r in reports):
        raise ValueError("No eligible paired crops")
    weights = {name:digest(WEIGHTS/(name+".pt")) for name in ("lattice","figure-groups","groups")}
    (OUT/"lattice-review.json").write_text(json.dumps(dict(
        review_only=True,reports=reports,weights=weights),indent=2,allow_nan=False)+"\n")
    if any(not p["verified"] for r in reports for p in r["pairs"]):
        raise SystemExit("Drafts are not verified pairs")


if __name__=="__main__":
    main()
