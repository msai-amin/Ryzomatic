"""Adjudicate four reviewed references without editing the original labels."""

import hashlib
import json
from pathlib import Path

from PIL import Image

from artifacts import ROOT, evidence, load_page
from native_cells import optical
from neighbor_bands import measure, padded, pixels, single_line
from placement_gate import adjacent, audit, complete
from raster_review import line_text, vision
from stage_rasters import independent


def resolve(options, *, row=None, column=None):
    matching = [o for o in options if (row is None or row in o["rows"])
                and (column is None or column in o["columns"])]
    return matching[0] if len(matching) == 1 else None


def inside(token, box):
    x,y,r,b = token["box"]
    return box[0]*2 <= x+r < box[2]*2 and box[1]*2 <= y+b < box[3]*2


class Page:
    def __init__(self, pdf):
        path = ROOT/"input"/(pdf+".json")
        self.scan, key = load_page(path)
        self.png = path.with_suffix(".png")
        self.first = Image.open(self.png).convert("L")
        self.other = independent(path, key)
        self.layers = pixels(self.first), pixels(self.other.resize(self.first.size, Image.Resampling.LANCZOS))

    def verify(self, box, expected):
        marks = [measure(layer,box) for layer in self.layers]
        if not all(marks) or max(abs(a-b) for a,b in zip(*marks)) > 3:
            raise ValueError("Unstable ink")
        small = marks[0][3]-marks[0][1] < 16
        rect = padded(self.layers[0], marks[0], 4)
        path = ROOT/"raster-only"/self.png.name if small else self.png
        high = [2*x for x in rect]
        observed = vision(path, [high if small else rect])[0]
        readings = [single_line(self.first.crop(rect)), single_line(self.other.crop(high))]
        votes = [optical(line) for line in readings if optical(line)]
        if line_text(observed) != expected or not votes or any(s != expected for s in votes):
            raise ValueError(f"Conflicting reading at {box}")
        return dict(marks=marks, vision=observed, tesseract=readings)

    def parts(self, cell, fields):
        tokens = sorted((t for t in self.scan["tokens"] if inside(t,cell["box"])), key=lambda t:t["box"][1])
        evidence(self.scan, [[tokens]], True)
        if len(tokens) != len(fields) or " ".join(t["text"] for t in tokens) != cell["literal"]:
            raise ValueError("Invalid multiline expansion")
        parts = {key: dict(token=t, **self.verify(t["box"],t["text"]))
                 for key,t in zip(fields,tokens,strict=True)}
        for i,layer in enumerate(self.layers):
            marks = [p["marks"][i] for p in parts.values()]
            split = (marks[0][3]+marks[1][1])//2
            x,y,r,b = cell["box"]
            if (not marks[0][3] < split < marks[1][1]
                    or not complete(layer[0],[x,y,r,split],marks[0])
                    or not complete(layer[0],[x,split,r,b],marks[1])):
                raise ValueError("Incomplete component evidence")
        return parts


def fiscal_context(scan, record, pair):
    # The period names come only from the independently reviewed filing.
    # Require matching adjacent figures and change percentages on the PDF.
    start = scan["text"].split("Reported EPS\n")
    if len(start) != 2 or "\n9 Months\n" not in start[1]:
        raise ValueError("Missing reported EPS context")
    before, after = start[1].split("\n9 Months\n",1)
    if (before.splitlines()[-4:] != record["previous"] or after.splitlines()[:4] != record["current"]
            or [c["literal"] for c in pair] != record["current"][:2]
            or any(c["row"] != record["row"] or c["reasons"] != ["period headers missing"] for c in pair)):
        raise ValueError("Earnings release context mismatch")
    return dict(periods=record["columns"], citation=record["source"], location=record["location"])


def review(page, record, link, cells):
    pair = [cells[link[k]["start"]] for k in ("first","second")]
    a,b = pair
    if not adjacent(a,link["direction"],b):
        raise ValueError("Not adjacent")
    result = dict(rows=[a["row"],b["row"]], columns=[a["column"],b["column"]], cells=pair)
    kind = record["kind"]
    if kind == "external_header":
        result["source"] = fiscal_context(page.scan,record,pair)
        result["columns"] = record["columns"]
    elif kind == "multiline":
        parts = [page.parts(cell,record["fields"]) for cell in pair]
        if any(token not in [v["token"] for v in part.values()]
               for token,part in zip([link["first"],link["second"]],parts)):
            raise ValueError("Original span not present in expansion")
        result["components"] = parts
    elif a["reasons"] or b["reasons"]:
        raise ValueError("Cannot disambiguate incomplete cells")
    elif kind == "column":
        left,_,right,_ = a["box"]
        header, = [h for h in record["headers"] if left <= h[0] < h[2] <= right and h[3] < a["box"][1]]
        result["context"] = page.verify(header,a["column"])
    elif kind == "row":
        result["context"] = []
        for cell in pair:
            x,y,_,bottom = cell["box"]
            key, = [t for t in page.scan["tokens"] if t["text"] == cell["row"] and inside(t,[0,y,x,bottom])]
            result["context"].append(dict(token=key, **page.verify(key["box"],key["text"])))
    else:
        raise ValueError("Unsupported review")
    return result


def main():
    report, witnesses = audit()
    root = Path(__file__).parent
    contexts = json.loads((root/"reference-context.json").read_bytes())
    held = {k for k,v in report["holds"].items() if v}
    if (hashlib.sha256((root/"placement-review.json").read_bytes()).hexdigest() != contexts["review"]
            or held != set(contexts["records"])):
        raise ValueError("Needs new context review")
    results = {}
    for rid, record in contexts["records"].items():
        links = witnesses[rid]
        pdf, = {link["pdf"] for link in links}
        page = Page(pdf)
        options = [review(page,record,link,report["cells"][pdf]) for link in links]
        ambiguous = record["kind"] in ("row","column")
        if (resolve(options) is None) != ambiguous:
            raise ValueError("Unexpected number of placements")
        if ambiguous:
            axis = record["kind"]
            for option in options:
                if resolve(options,**{axis:option[axis+"s"][0]}) is not option:
                    raise ValueError("Insufficient context to disambiguate")
        results[rid] = dict(source=page.scan["digest"], kind=record["kind"], options=options,
                            needs_context=ambiguous, full_literal=record["kind"] != "multiline")
        print(pdf[7:13], record["kind"], len(options), "placements")
    (ROOT/"reference-checkpoint.json").write_text(json.dumps(
        dict(original=report["totals"], reviews=results, review_only=True),indent=2,allow_nan=False)+"\n")


if __name__ == "__main__":
    main()
