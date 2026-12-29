"""Optical-only follow-up. Crops are image evidence, never UTF-16 spans."""

import json
import re
import subprocess
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from native_cells import adjudicate, display, optical, spaced_ratio
from natural import score_positions
from stage_rasters import independent
from verify_cells import read_cell
from wrapped_cells import line_words, matched_bands


def vision(path, rects):
    if not rects:
        return []
    output = subprocess.run([str(ROOT/"read-bands"), str(path)], input=json.dumps(rects).encode(),
                            capture_output=True, check=True, timeout=120)
    return json.loads(output.stdout)


def line_text(reading):
    if reading and all(.8 <= word["confidence"] <= 1 for word in reading):
        return " ".join(word["text"] for word in reading)


def apostrophe(word, votes):
    if len(votes) != 2 or votes[0] != votes[1] or word == votes[0]:
        return False
    # Only a typographic variant within a word, never a prime or a digit.
    return re.sub(r"(?<=[^\W\d_])\u2019(?=[^\W\d_])", "'", votes[0]) == word


def final_marks(image, mark):
    ink = (np.asarray(image.crop(mark)) < 165).astype("uint8")
    height, width = ink.shape
    pieces = sorted(cv2.connectedComponentsWithStats(ink)[2][1:].tolist())
    if len(pieces) < 4:
        return False
    first, second, last = pieces[-3:]
    return (all(y < .15*height and .2*height < h < .5*height and w < .26*height
                for x, y, w, h, area in (first, second))
            and first[0]+first[2] < second[0] and second[0]+second[2] < last[0]
            and last[0]+last[2] == width and last[1] > .6*height
            and .06*height < last[2] < .25*height and .06*height < last[3] < .25*height)


def reread(scan, first, other, line, observation):
    mark, rect = line
    word = line_text(observation)
    if not word:
        return None
    x, y, r, b = mark
    doubled = [2*v for v in mark]
    other_rect = [2*v for v in rect]
    reads = [read_cell(other.crop(other_rect)), read_cell(first.crop(rect))]
    if not any(optical(row) for row in reads):
        reads.append(read_cell(other.crop((2*x-12, 2*y-4, 2*r+12, 2*b+4))))
    votes = [optical(row) for row in reads if optical(row)]
    if not votes:
        return None
    compact = word.replace(" ", "")
    ratio = spaced_ratio(compact, first, mark)
    text, method = word, "dual"
    if ratio:
        if (spaced_ratio(compact, other, doubled) != ratio
                or any(v.replace(" ", "") != compact for v in votes)):
            return None
        text, method = ratio, "gap"
    elif (len(votes) == 2 and votes[0] == votes[1] and votes[0].endswith("\u201d.")
          and word == votes[0][:-2]+'"'):
        if not final_marks(first, mark) or not final_marks(other, doubled):
            return None
        text, method = votes[0], "printed-punctuation"
    elif apostrophe(word, votes):
        text, method = votes[0], "printed-apostrophe"
    elif word not in votes:
        return None
    elif any(v != word for v in votes):
        prior = line_words(scan, [line])
        if not prior or " ".join(w["text"] for w in prior[0]) != word:
            return None
        method = "confirmed-by-page-ocr"
    return dict(text=text, method=method, vision=observation, tesseract=reads)


def retry(path, fingerprint, previous):
    scan, key = load_page(path)
    if key != fingerprint:
        raise ValueError("Changed raster export")
    first = Image.open(path.with_suffix(".png")).convert("L")
    # The second raster must be staged separately from this run. Do not
    # open a PDF or its text layer in the recognition process.
    other = independent(path, key)
    if other.size != tuple(2*x for x in first.size):
        raise ValueError("Unexpected independent raster size")
    tracks = matched_bands(first, other, previous["shape"])
    retained = [p for p in previous["positions"] if p["supported"]]
    for p in retained:
        tracks.pop((p["row"]-1, p["column"]-1), None)
    boxes = [rect for lines in tracks.values() for _, rect in lines]
    observations = iter(vision(path.with_suffix(".png"), boxes))
    recovered = {}
    for (i, j), lines in tracks.items():
        audit = [reread(scan, first, other, line, next(observations)) for line in lines]
        if not all(audit):
            continue
        text = display([item["text"] for item in audit])
        if not text:
            continue
        box = [f(mark[k] for mark, _ in lines) for k, f in enumerate((min, min, max, max))]
        recovered[i+1, j+1] = dict(row=i+1, column=j+1, lines=lines, supported=True, audit=audit,
                                   token=dict(text=text, box=box, method="image-only"))
    if next(observations, None) is not None:
        raise ValueError("Extra OCR observations")
    for row in previous["withheld_rows"]:
        keys = [(row, col+1) for col in range(len(previous["shape"]["cols"]))]
        found = [recovered[k]["token"]["box"] for k in keys if k in recovered and len(recovered[k]["lines"]) == 1]
        if len(found) != len(keys) or max(b[1] for b in found) >= min(b[3] for b in found):
            for k in keys:
                recovered.pop(k, None)
    return dict(positions=retained+list(recovered.values()), added=len(recovered))


def main():
    data = json.loads((ROOT/"wrapped-checkpoint.json").read_bytes())
    if data["wrapped"] != dict(correct=86, total=111, errors=1) or len(data["pages"]) != 5:
        raise ValueError("Changed wrapped comparator")
    pages = data["pages"]
    trials = [retry(ROOT/"input"/"natural"/(p["pdf"]+".json"), p["fingerprint"], p["wrapped"]) for p in pages]
    sources = json.loads(Path(__file__).with_name("natural-review.json").read_bytes())
    reviewed = adjudicate(sources)
    results, failures = [], []
    for p, proposal, source in zip(pages, trials, sources, strict=True):
        if p["digest"] != source["digest"] or p["pdf"] != source["pdf"]:
            raise ValueError("Changed validation page")
        frozen = score_positions(proposal, source, p["scale"])
        checked = score_positions(proposal, reviewed[p["digest"]], p["scale"])
        print(p["pdf"][:6], proposal["added"], "new; frozen", frozen["correct"],
              "reviewed", checked["correct"], "/", checked["total"], "errors", len(checked["errors"]))
        if checked["errors"] or checked["missed"] or frozen["correct"] < p["wrapped_score"]["correct"]:
            failures.append(p["pdf"])
        results.append(dict(pdf=p["pdf"], digest=p["digest"], proposal=proposal, frozen=frozen, reviewed=checked))
    if sum(p["frozen"]["correct"] for p in results) < 107 or sum(t["added"] for t in trials) != 24:
        failures.append("optical coverage regressed")
    report = dict(pages=results, blockers=failures, review_only=True)
    (ROOT/"raster-checkpoint.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n")
    if failures:
        raise SystemExit("Incomplete optical placements")


if __name__ == "__main__":
    main()
