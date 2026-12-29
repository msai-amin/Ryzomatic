"""Recover complete lines without treating an OCR paragraph as a single token."""

from statistics import median

import numpy as np
from PIL import Image

from display_structure import runs
from independent_cells import agrees, read
from open_layout import aligned_columns, distinct_rows, model_shape, separated
from predict import boxes, crop_box
from ruled_headers import words_in


def bands(ink, shape):
    """Measure each column separately. A wrap must stay in its detected row."""
    rows, cols = shape["rows"], shape["cols"]
    if (len(rows) < 4 or len(cols) < 2 or shape["headers"] != [0]
            or shape["parents"] or shape["spanning"] or not separated(rows) or not separated(cols)):
        return None
    pitch = median(b-a for a, b in rows)
    pad = round(.35*pitch)
    cuts = [(a[1]+b[0])//2 for a, b in zip(cols, cols[1:])]
    xs = [max(0, cols[0][0]-pad), *cuts, min(ink.shape[1], cols[-1][1]+pad)]
    y, end = max(0, rows[0][0]-pad), min(ink.shape[0], rows[-1][1]+pad)
    gutter = max(2, round(pitch*.08))
    # Occasionally the detector overlaps the paragraph below the grid.
    # Require a full-width blank band before any ink crossing a gutter.
    limit = rows[-1][1]
    crossings = [a+y for x in cuts for a, _ in runs(ink[y:end,x-gutter:x+gutter].any(1))
                 if a+y >= rows[0][0]]
    if crossings and min(crossings) < end:
        stop = min(crossings)
        if stop < limit-.35*pitch:
            return None
        spaces = runs(~ink[rows[-1][0]:stop, xs[0]:xs[-1]].any(1))
        guard = [rows[-1][0]+(a+b)//2 for a,b in spaces if b-a >= 3]
        if not guard or guard[-1] < limit-.35*pitch:
            return None
        end = limit = guard[-1]
    if any(ink[rows[0][0]:limit, x-gutter:x+gutter].any() for x in cuts):
        return None
    result = {}
    for j, (x, right) in enumerate(zip(xs, xs[1:])):
        area = ink[y:end, x:right]
        lines = []
        for top, bottom in runs(area.sum(1) > 1):
            if bottom-top < max(6, .34*pitch):
                continue
            mid = y+(top+bottom)/2
            if not rows[0][0] <= mid <= rows[-1][1]:
                continue
            hits = [i for i, (a, b) in enumerate(rows) if a <= mid < b]
            if len(hits) != 1 or bottom-top > 1.3*pitch:
                return None
            pts = np.flatnonzero(area[top:bottom].any(0))
            lines.append((hits[0], [x+int(pts[0]), y+top, x+int(pts[-1])+1, y+bottom]))
        for k, (i, mark) in enumerate(lines):
            rect = [x, max(y, mark[1]-pad), right, min(end, mark[3]+pad)]
            if k:
                rect[1] = max(rect[1], (mark[1]+lines[k-1][1][3])//2)
            if k+1 < len(lines):
                rect[3] = min(rect[3], (mark[3]+lines[k+1][1][1])//2)
            result.setdefault((i, j), []).append((mark, rect))

    # A blank corner header is allowed. Never fill a missing body column
    # or reinterpret an orphaned continuation as the start of a new row.
    anchors = []
    for i in range(len(rows)):
        row = [result.get((i, j), []) for j in range(len(cols))]
        if i == 0 and len(cols) >= 3 and not row[0]:
            row = row[1:]
        if any(not 1 <= len(cell) <= 3 for cell in row):
            return None
        starts = [cell[0][0][1] for cell in row]
        if max(starts)-min(starts) > .4*pitch:
            return None
        if i:
            anchors.append([(cell[0][0][0], cell[0][0][2]) for cell in row])
    if not aligned_columns(anchors, .7*pitch):
        return None
    return result


def matched_bands(first, other, shape):
    a = bands(np.asarray(first) < 165, shape)
    b = bands(np.asarray(other.resize(first.size, Image.Resampling.LANCZOS)) < 165, shape)
    if not a or not b or a.keys() != b.keys():
        return {}
    agreed = {}
    for key, lines in b.items():
        if len(lines) != len(a[key]):
            continue
        if all(abs(x-y) <= 5 for (mark, _), (prior, _) in zip(lines, a[key], strict=True)
               for x, y in zip(mark, prior, strict=True)):
            agreed[key] = lines
    return agreed


def line_words(page, lines):
    rect = list(lines[0][1])
    rect[3] = lines[-1][1][3]
    # Vision boxes include leading. For wrapped cells allow bounded box
    # padding, but assign word centers only inside the original ink bands.
    if len(lines) > 1:
        pad = int(min(mark[3]-mark[1] for mark, _ in lines)*.15)
        rect[1] -= pad
        rect[3] += pad
    groups = [[] for _ in lines]
    for token in words_in(page, rect):
        x, y, r, b = token["box"]
        hits = [k for k, (_, (_, t, _, z)) in enumerate(lines) if t <= (y+b)/2 < z]
        if len(hits) != 1:
            return []
        groups[hits[0]].append(token)
    for words, (mark, _) in zip(groups, lines, strict=True):
        words.sort(key=lambda w: w["box"][0])
        if (not words or any(a["end"] > b["start"] for a, b in zip(words, words[1:]))
                or words[0]["box"][0] > mark[0]+3 or words[-1]["box"][2] < mark[2]-3):
            return []
    return groups


def internal_gap(ink, mark):
    x, y, right, bottom = mark
    columns = ink[y:bottom, x:right].any(0)
    return any(b-a >= .5*(bottom-y) for a, b in runs(~columns) if a and b < len(columns))


def corroborate(lines, groups, readings):
    if not groups or len(groups) != len(lines) or len(readings) != len(lines):
        return None
    if not all(agrees(words, reading) for words, reading in zip(groups, readings, strict=True)):
        return None
    if any(row[-1]["text"].endswith(("-", "\u00ad", "\u2010")) for row in groups[:-1]):
        return None
    # The display string is not a contiguous quote. Keep every source
    # range and line, even when the source stream interleaves columns.
    parts = [w for row in groups for w in row]
    spans = sorted((w["start"], w["end"]) for w in parts)
    if any(a[1] > b[0] for a, b in zip(spans, spans[1:])):
        return None
    combined = " ".join(w["text"] for w in parts)
    box = [min(w["box"][0] for w in parts), min(w["box"][1] for w in parts),
           max(w["box"][2] for w in parts), max(w["box"][3] for w in parts)]
    return dict(text=combined, box=box, parts=groups)


def positions(page, first, other, shape, withheld):
    result = []
    ink = np.asarray(first) < 165
    for (i, j), lines in matched_bands(first, other, shape).items():
        if i+1 in withheld:
            continue
        groups = line_words(page, lines)
        if not groups or any(len(words) == 1 and internal_gap(ink, mark)
                             for words, (mark, _) in zip(groups, lines, strict=True)):
            continue
        readings = [read(other, rect, 0) for _, rect in lines]
        token = corroborate(lines, groups, readings)
        if token:
            result.append(dict(row=i+1, column=j+1, token=token, supported=True,
                               lines=lines, readings=readings))
    return result


def retry(model, image, page, other, prediction):
    """Try the detector alone. Never use a supplied or annotated rectangle."""
    if len(prediction["detections"]) != 1:
        return None
    first = image.convert("L")
    prior = prediction["refined"]
    if prior:
        shape, withheld = prior["shape"], prior["withheld_rows"]
        if not separated(shape["rows"]):
            area = crop_box(image, prediction["detections"][0], 20)
            objects, duplicates = distinct_rows(list(boxes(model, image.crop(area))), area, page)
            shape = model_shape(objects, area)
            withheld = [i+1 for i in duplicates]
    elif "trimmed" in prediction:
        # A portrait crop can collapse several close rows. Retry structure
        # once at a different aspect ratio; read only original page pixels.
        area = crop_box(image, prediction["trimmed"], 20)
        crop = image.crop(area)
        height = round(crop.height*2/3)
        scale = crop.height/height
        objects = boxes(model, crop.resize((crop.width, height)))
        shape = model_shape([(k, (l, t*scale, r, b*scale)) for k, (l, t, r, b) in objects], area)
        if len(shape["cols"]) != 2 or len(shape["rows"]) != prediction["track_count"]:
            return None
        withheld = []
    else:
        return None
    found = positions(page, first, other, shape, withheld)
    occupied = {(p["row"], p["column"]): p for p in (prior or {}).get("positions", []) if p["supported"]}
    for candidate in found:
        key = candidate["row"], candidate["column"]
        if key in occupied and candidate["token"]["text"] != occupied[key]["token"]["text"]:
            raise ValueError("Conflicting full-cell readings")
        occupied.setdefault(key, candidate)
    return dict(shape=shape, positions=list(occupied.values()), withheld_rows=withheld)
