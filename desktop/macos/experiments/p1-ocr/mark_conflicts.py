"""Development replay only: strong disagreements veto, never invert a mark."""

from collections import Counter
import json

from mark_confirmation import holdout
from mark_spectra import SPECTRA
from physical_marks import MANIFEST, OUT, labels, render, tiles
from tail_witness import FRESH, component, optical_mark


def arbitrate(tile,prior,reads):
    mark = optical_mark(reads)
    if prior!="unknown":
        return "unknown" if mark and mark!=prior else prior
    if mark!="tail":
        return prior
    # Faint print: require the same descending component in three lighter
    # masks. A conflicting high-contrast candidate cannot be auto-replaced.
    cuts = [component(tile,k) for k in (190,205,220)]
    if (all(v and v[0]=="tail" for v in cuts)
            and max(v[1] for v in cuts)<min(v[2] for v in cuts)):
        return "tail"
    return prior


def replay(paper,first,second):
    gray,raster = render(paper,False)
    if any(r["source"]!=paper["sha256"] or r["raster"]!=raster for r in (first,second)):
        raise ValueError("Changed physical source")
    records = []
    for (box,tile),a,b in zip(tiles(gray,paper["regions"]),first["records"],
                              second["records"],strict=True):
        if a["box"]!=box or b["box"]!=box or a["followup"]!=b["prior"]:
            raise ValueError("Mismatched punctuation evidence")
        value = arbitrate(tile,b["value"],a["reads"])
        records.append(dict(box=box,prior=b["value"],value=value))
    totals = Counter()
    for r,label in zip(records,labels(paper["regions"]),strict=True):
        if r["prior"]==label and r["value"]!=label:
            raise ValueError("Lost correct mark")
        totals[label+"_"+r["value"]] += 1
    return dict(source=paper["sha256"],raster=raster,records=records,counts=totals)


def main():
    prior = json.loads((OUT/"mark-recheck.json").read_bytes())["development"]
    groups = dict(corroborated=json.loads(MANIFEST.read_bytes()),
                  confirmation=holdout(),spectra=[SPECTRA])
    groups["fresh-tail"] = [FRESH]
    reports = {}
    total = Counter()
    for name,papers in groups.items():
        base = json.loads((OUT/(name+".json")).read_bytes())
        if name=="spectra":
            first,second = [base["before"]],[base["after"]]
        else:
            first,second = base["reports"],prior[name]
        reports[name] = [replay(*triple) for triple in zip(papers,first,second,strict=True)]
        counts = sum((r["counts"] for r in reports[name]),Counter())
        total += counts
        print(name,counts)
    (OUT/"conflicts.json").write_text(json.dumps(dict(
        review_only=True,development=reports,counts=total),indent=2)+"\n")
    print("Total",total)
    if total!=Counter(point_point=249,tail_tail=407,integer_unknown=51):
        raise SystemExit("Unresolved physical punctuation")


if __name__=="__main__":
    main()
