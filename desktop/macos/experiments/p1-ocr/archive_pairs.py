"""Reference-edition audit only. Never imported by the primary reader."""

import json
import re

from counter_audit import audit
from edition_audit import OUT, SHA
from edition_recheck import readings
from paired_gate import split
from third_reader import collect


def reconcile(reads,dash,earlier,resolution):
    if len(reads)!=2:
        raise ValueError("Missing archival OCR view")
    if dash:
        if earlier or any(re.search(r"\d",r["text"]) for r in reads):
            return
        return "-"
    a,b = reads
    text = a["text"]
    if text!=b["text"] or not re.fullmatch(r"[0-9]{4}\.[0-9]{3}",text):
        return
    if any(len(r["scores"])!=len(text) for r in reads):
        return
    # Require one strong whole read, exact repetition on the other
    # raster and prior corroboration from the other optical methods.
    if max(min(r["scores"]) for r in reads)<.8:
        return
    if not earlier or not earlier["corroborated"] or text!=earlier["shape"]:
        return
    if earlier["conflict"] and resolution!=text:
        return
    return text


def main():
    records = collect("archive")
    _,items,decisions = readings()
    earlier = {(r["row"],r["column"]):r for r in decisions}
    resolved = {(r["row"],r["column"]):r["value"] for r in audit(items,decisions) if r["resolved"]}
    values = []
    for i,r in enumerate(records):
        loc = r["inputs"]
        key = divmod(i,3)
        if key!=(loc["row"],loc["column"]) or loc["dash"]!=(key not in earlier):
            raise ValueError("Changed archive placement")
        values.append(reconcile(r["reads"],loc["dash"],earlier.get(key),resolved.get(key)))
    if len(values)!=66 or len(earlier)!=46 or len(decisions)!=46:
        raise ValueError("Incomplete archival layout")
    # Reference text is opened only after every reading has been fixed.
    paper, = [p for p in split()[1] if p.get("reference_sha256")==SHA]
    expected = [v for row in paper["reference"] for v in row.split()]
    matches = [v==t for v,t in zip(values,expected,strict=True)]
    complete = [all(matches[i:i+6]) for i in range(0,len(values),6)]
    lines = ["# Table 24: archival pair cross-check","",
             "Reference print only, page 25, empty weighing bottles (mg).",
             "Not verification of the primary scan. A dash is a printed leader.",
             "Row 12, bottle 6 retains a competing earlier OCR reading; see counter-audit.md.","",
             "| Pair | Row | Bottle 3 | Bottle 6 | Bottle 25 | Pair match |",
             "| --- | --- | --- | --- | --- | --- |"]
    for i in range(22):
        row = [v or "?" for v in values[i*3:i*3+3]]
        verdict = "yes" if complete[i//2] else "no"
        lines.append(f"| {i//2+1} | {i+1} | "+" | ".join(row)+f" | {verdict} |")
    (OUT/"reference-pairs.md").write_text("\n".join(lines)+"\n")
    (OUT/"reference-pairs.json").write_text(json.dumps(dict(
        reference_only=True,source=SHA,values=values,complete=complete),indent=2)+"\n")
    print("Archival matches",sum(matches),"of 66; complete pairs",sum(complete),"of 11")
    if not all(complete):
        raise SystemExit("Unresolved reference pair")


if __name__=="__main__":
    main()
