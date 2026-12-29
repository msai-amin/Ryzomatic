"""Review only: confirm missing visual bands on PDFs with native text."""

import hashlib
import json
import re
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image

from artifacts import ROOT, evidence, load_page
from display_structure import runs
from independent_cells import read, render
from verify_cells import read_cell
from wrapped_cells import line_words, matched_bands


@lru_cache(maxsize=1)
def dictionary():
    words = Path("/usr/share/dict/words")
    return set(words.read_text().splitlines()) if words.is_file() else set()


def display(lines):
    result = lines[0]
    for line in lines[1:]:
        if result.endswith("-"):
            left, right = result.split()[-1][:-1], line.split()[0]
            if (not left.islower() or not right.islower() or left in dictionary()
                    or right in dictionary() or left+right not in dictionary()):
                return None
            result = result[:-1]+line
        else:
            result += " "+line
    return result


def spaced_ratio(text, image, mark):
    # PDF fonts can position consecutive characters with no space code.
    # Only split when each glyph has a separate, measurable ink projection.
    if not re.fullmatch(r"[0-9]+:[0-9]+(?:\.[0-9]+)?", text):
        return None
    ink = np.asarray(image.crop(mark)) < 165
    glyphs = runs(ink.any(0))
    if len(glyphs) != len(text):
        return None
    gaps = [b[0]-a[1] for a, b in zip(glyphs, glyphs[1:])]
    spaces = [i for i, gap in enumerate(gaps) if gap >= len(ink)*.5]
    return text.replace(":", ": ") if spaces == [text.index(":")] else None


def native_words(page, line):
    (x, y, r, b), (left, top, right, bottom) = line
    words = []
    for token in page["tokens"]:
        l, t, end, z = token["box"]
        if left <= (l+end)/2 < right and top <= (t+z)/2 < bottom:
            if l < left-2 or end > right+2 or not (t < b and z > y):
                return []
            words.append(token)
    words.sort(key=lambda item: item["box"][0])
    if (not words or words[0]["box"][0] > x+5 or words[-1]["box"][2] < r-5
            or any(a["end"] > b["start"] for a, b in zip(words, words[1:]))):
        return []
    evidence(page, [[words]], True)
    return words


def optical(reading):
    if reading and all(80 <= confidence <= 100 for _, confidence in reading):
        return " ".join(s for s, _ in reading)


def verify_line(page, scan, first, other, line):
    words = native_words(page, line)
    if not words:
        return None
    mark, rect = line
    x, y, r, b = mark
    raw = " ".join(w["text"] for w in words)
    reads = [read(other, rect, 0), read_cell(first.crop(rect))]
    # Never correct digits, signs or words on the strength of OCR alone.
    text = raw.replace("\u2019\u2019", "\u201d")
    compact = text.replace(" ", "")
    ratio = spaced_ratio(compact, first, mark)
    needed = 2 if ratio else 1
    if sum(bool(optical(row)) for row in reads) < needed:
        reads.append(read_cell(other.crop((2*x-12, 2*y-4, 2*r+12, 2*b+4))))
    votes = [optical(row) for row in reads]
    vision = None
    if ratio:
        if (spaced_ratio(compact, other, [2*v for v in mark]) != ratio
                or sum(bool(v) for v in votes) < needed
                or any("".join(word for word, _ in row) != compact for row in reads)):
            return None
        text = ratio
    elif text not in votes:
        if (not votes[0] or votes[0] != votes[1] or votes[0].replace(" ", "") != compact):
            return None
        text = votes[0]
    elif any(v and v != text for v in votes):
        vision = line_words(scan, [line])
        if not vision or " ".join(t["text"] for t in vision[0]) != raw:
            return None
    return dict(raw=raw, text=text, parts=words, readings=reads, vision=vision, mark=mark, rect=rect)


def retry(prediction):
    prior = prediction["wrapped"]
    if not prior:
        return None
    name = prediction["pdf"]+".json"
    path = ROOT/"input"/"natural"/name
    page, fingerprint = load_page(path)
    native = json.loads((ROOT/"native-words"/name).read_bytes())
    pdf = ROOT.parent/"independent"/"natural"/prediction["pdf"]
    if (fingerprint != prediction["fingerprint"] or page["digest"] != native["digest"]
            or hashlib.sha256(pdf.read_bytes()).hexdigest() != native["digest"]):
        raise ValueError("Mismatched PDF, raster or native evidence")
    first = Image.open(path.with_suffix(".png")).convert("L")
    other = render("natural/"+prediction["pdf"], first.size)
    tracks = matched_bands(first, other, prior["shape"])
    retained = [p for p in prior["positions"] if p["supported"]]
    previous = {(p["row"], p["column"]) for p in retained}
    proposed, occupied = {}, set()
    for (i, j), lines in tracks.items():
        key = i+1, j+1
        if key in previous:
            continue
        audit = [verify_line(native, page, first, other, line) for line in lines]
        if not all(audit):
            continue
        text = display([row["text"] for row in audit])
        if not text:
            continue
        parts = [row["parts"] for row in audit]
        words = [word for part in parts for word in part]
        spans = {(w["start"], w["end"]) for w in words}
        if len(spans) != len(words) or spans & occupied:
            raise ValueError("Native range reused across cells")
        occupied.update(spans)
        box = [f(w["box"][k] for w in words) for k, f in enumerate((min, min, max, max))]
        proposed[key] = dict(row=i+1, column=j+1, lines=lines, supported=True, audit=audit,
                             token=dict(text=text, box=box, parts=parts, method="PDFKit"))

    # For rows formerly withheld due to duplicate detector rectangles,
    # require one tight cross-column baseline and a complete native row.
    for row in prior["withheld_rows"]:
        keys = [(row, j+1) for j in range(len(prior["shape"]["cols"]))]
        if not all(k in proposed and len(proposed[k]["lines"]) == 1 for k in keys):
            for key in keys:
                proposed.pop(key, None)
            continue
        marks = [proposed[k]["lines"][0][0] for k in keys]
        if max(m[1] for m in marks) >= min(m[3] for m in marks):
            for key in keys:
                proposed.pop(key)
    return dict(positions=retained+list(proposed.values()), added=len(proposed))


def adjudicate(sources):
    review = json.loads(Path(__file__).with_name("natural-adjudication.json").read_bytes())
    if hashlib.sha256(Path(__file__).with_name("natural-review.json").read_bytes()).hexdigest() != review["reference"]:
        raise ValueError("Original visual labels changed")
    revised = {s["digest"]: dict(s, rows=[row[:] for row in s["rows"]]) for s in sources}
    seen = set()
    for rule in review["entries"]:
        key = rule["digest"], rule["row"], rule["column"]
        if key in seen or rule["row"] < 1 or rule["column"] < 1:
            raise ValueError("Duplicate or invalid source correction")
        seen.add(key)
        revised[rule["digest"]]["rows"][rule["row"]-1][rule["column"]-1] = rule["reading"]
    return revised


if __name__ == "__main__":
    from natural import score_positions

    data = json.loads((ROOT/"wrapped-checkpoint.json").read_bytes())
    # Inference never sees the corrected labels, frozen scores or reference bounds.
    proposals = [retry({k: p[k] for k in ("pdf", "fingerprint", "wrapped")}) for p in data["pages"]]
    sources = json.loads(Path(__file__).with_name("natural-review.json").read_bytes())
    revised = adjudicate(sources)
    results, failures = [], []
    for p, proposal, source in zip(data["pages"], proposals, sources, strict=True):
        if p["digest"] != source["digest"] or p["pdf"] != source["pdf"]:
            raise ValueError("Changed natural split")
        scale = p["scale"]
        frozen = score_positions(proposal, source, scale)
        checked = score_positions(proposal, revised[p["digest"]], scale)
        before = score_positions(p["wrapped"], source, scale)
        print(p["pdf"][:6], "added", proposal["added"], "frozen", frozen["correct"],
              "reviewed", checked["correct"], "/", checked["total"], "errors", len(checked["errors"]))
        if checked["errors"] or checked["missed"] or frozen["correct"] < before["correct"]:
            failures.append(p["pdf"])
        results.append(dict(pdf=p["pdf"], digest=p["digest"], proposal=proposal, frozen=frozen, reviewed=checked))
    if data["wrapped"] != dict(correct=86, total=111, errors=1):
        raise ValueError("Changed wrapped control")
    if sum(p["proposal"]["added"] for p in results) != 24 or sum(p["frozen"]["correct"] for p in results) != 107:
        failures.append("Changed coverage or frozen reference result")
    report = dict(pages=results, blockers=failures, review_only=True)
    (ROOT/"native-checkpoint.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
    if failures:
        raise SystemExit("Incomplete native review")
