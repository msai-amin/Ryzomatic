"""Reference-only arbitration of a single differing glyph, never a scan correction."""

from collections import Counter
import json
import re

import cv2
import numpy as np
from PIL import Image

from edition_audit import glyph_windows, regions
from edition_recheck import OUT, readings, transcription


def enclosed(tile):
    # A counter is a paper component enclosed by ink. Discard edge
    # components and tiny pinholes. Unstable topology cannot break a tie.
    paper = np.percentile(tile,99)
    if paper-np.percentile(tile,5)<50:
        return None
    results = set()
    for fraction in (.82,.85,.88):
        mask = (tile>paper*fraction).astype(np.uint8)
        components = cv2.connectedComponentsWithStats(mask,connectivity=4)[2][1:]
        results.add(any(x>0 and y>0 and x+w<tile.shape[1] and y+h<tile.shape[0]
                        and n>=.01*tile.size for x,y,w,h,n in components.tolist()))
    return results.pop() if len(results)==1 else None


def separate(observation,bank,pair,proposed,other):
    if observation is None or proposed==other:
        return False
    for char,expected in ((proposed,observation),(other,not observation)):
        samples = [(i,v) for i,c,v in bank if i!=pair and c==char]
        if len({i for i,_ in samples})<2 or any(v!=expected for _,v in samples):
            return False
    return True


def dispute(decision):
    value = decision["shape"]
    if (not decision["corroborated"] or decision["original"]=="unresolved"
            or not value or not re.fullmatch(r"[0-9]{4}\.[0-9]{3}",value)):
        return
    alternatives = {v.replace(". ",".") for v in decision["words"] if v}
    if len(alternatives)!=2 or value not in alternatives:
        return
    rival, = alternatives-{value}
    if not re.fullmatch(r"[0-9]{4}\.[0-9]{3}",rival):
        return
    changes = [(i,a,b) for i,(a,b) in enumerate(zip(value.replace(".",""),rival.replace(".","")))
               if a!=b]
    if len(changes)==1:
        return changes[0]


def audit(items,decisions):
    bank,observed = [],[]
    for (r,_,tile),d in zip(items,decisions,strict=True):
        windows = glyph_windows(tile)
        marks = [enclosed(g) for g in windows]
        observed.append(marks)
        if r["optical"] and not d["conflict"]:
            bank.extend((r["row"]//2,c,v) for c,v in
                        zip(r["optical"].replace(".",""),marks,strict=True))
    output = []
    for d,marks in zip(decisions,observed,strict=True):
        if not d["conflict"]:
            continue
        entry = dict(row=d["row"],column=d["column"],words=d["words"],resolved=False)
        output.append(entry)
        change = dispute(d)
        if not change:
            continue
        index,a,b = change
        pair = d["row"]//2
        # Challenge both directions on every donor, holding its pair out.
        donors = [(p,c,v) for p,c,v in bank if p!=pair and c in (a,b)]
        controls = [(separate(v,donors,p,c,b if c==a else a),
                     separate(v,donors,p,b if c==a else a,c)) for p,c,v in donors]
        resolved = (separate(marks[index],donors,pair,a,b)
                    and all(ok and not wrong for ok,wrong in controls))
        counts = Counter(c for _,c,_ in donors)
        entry.update(glyph=index,observed=marks[index],proposed=a,competing=b,
                     donors=counts,controls=len(controls),resolved=resolved,
                     value=d["shape"] if resolved else None)
    return output


def main():
    inputs,items,decisions = readings()
    results = audit(items,decisions)
    # Retain the raw conflict marker in the transcript, even when the
    # independent shape test agrees with the first reading.
    image = np.asarray(Image.open(OUT/"page.png").convert("L"))
    rows = transcription(decisions,regions(image))
    lines = ["# Table 24: archival reference only","",
             "Page 25, empty weighing bottles (mg). Not primary scan evidence.",
             "Asterisk: disputed optical reading. See the audit below.","",
             "| Pair | Row | Bottle 3 | Bottle 6 | Bottle 25 |",
             "| --- | --- | --- | --- | --- |"]
    for i,row in enumerate(rows):
        lines.append(f"| {i//2+1} | {i+1} | "+" | ".join(row)+" |")
    for d in results:
        verdict = d.get("value") or "unresolved"
        words = " vs ".join(v or "missing" for v in d["words"])
        lines.extend(["",f"Row {d['row']+1}, column {d['column']+1}: {words}.",
                      f"Counter audit: {verdict}. Donor tests: {d.get('controls',0)}."])
    (OUT/"counter-audit.md").write_text("\n".join(lines)+"\n")
    # Frozen labels check the outcome, never the topology classification.
    targets = json.loads((OUT/"audit.json").read_bytes())["targets"]
    by_slot = {(d["row"],d["column"]):d for d in decisions}
    resolved = {(d["row"],d["column"]):d["value"] for d in results if d["resolved"]}
    correct = 0
    for t in targets:
        key = (t["row"],t["column"])
        d = by_slot[key]
        if d["conflict"]:
            value = resolved.get(key)
        elif d["original"]=="both" or d["corroborated"]:
            value = d["shape"]
        else:
            value = None
        correct += value==t["label"]
    passed = (len(by_slot)==len(decisions)==46 and len(targets)==correct==44 and
              len({(t["row"],t["column"]) for t in targets})==44 and
              len(resolved)==len(results) and bool(results))
    (OUT/"counter-audit.json").write_text(json.dumps(dict(
        inputs=inputs,reference_only=True,results=results,correct=correct,passed=passed),
        indent=2,allow_nan=False)+"\n")
    print("Reference only",correct,"/",len(targets),results)
    if not passed:
        raise SystemExit("Reference dispute not resolved")


if __name__=="__main__":
    main()
