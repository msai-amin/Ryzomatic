"""Reconcile a decoder's premature closing fence with two independent rasters."""

import re

import numpy as np

from display_structure import runs
from structure_review import continuation


def square_edges(image, box, scale):
    """Require a straight stem and two horizontal arms pointing the same way."""
    mask = np.asarray(image.crop(tuple(scale*v for v in box))) < 165
    height, width = mask.shape
    edges = []
    for x, r in runs(mask.mean(axis=0) >= .75):
        if r-x > .07*height:
            return None
        y, b = np.flatnonzero(mask[:, x:r].any(axis=1))[[0, -1]]
        if not mask[y:b+1, x:r].any(axis=1).all():
            return None
        arms = []
        for band in (mask[y:y+5*scale], mask[b+1-5*scale:b+1]):
            intervals = [(x-l, end-r) for l, end in runs(band.any(0)) if l <= x and end >= r]
            if not intervals:
                return None
            left, right = intervals[0]
            if min(left, right) > scale or not .035*height <= max(left, right) <= .24*height:
                return None
            arms.append(right-left)
        if arms[0]*arms[1] <= 0 or abs(arms[0]-arms[1]) > 2*scale:
            return None
        edges.append(("[" if arms[0] > 0 else "]", x/width))
    return edges


def paired_fences(primary, alternate, parts):
    for part, expected in zip(parts, ("[", "]"), strict=True):
        a = square_edges(primary, part["box"], 1)
        b = square_edges(alternate, part["box"], 2)
        if not a or not b or len(a) != 1 or len(b) != 1:
            return False
        if a[0][0] != expected or b[0][0] != expected or abs(a[0][1]-b[0][1]) > .01:
            return False
    return True


def unwrapped(raw):
    # MFR can put a single line in an otherwise empty alignment environment.
    wrapper = re.fullmatch(r"\\begin\{aligned\}\s*\{(.+)\}\s*(?:\\\\)?\s*\\end\{aligned\}", raw.strip())
    return wrapper[1].strip() if wrapper else raw.strip()


def reconcile(layout, readings, primary, alternate):
    parts = layout["parts"]
    if layout["method"] != "continuation" or len(parts) != 2 or len(readings) != 2:
        return ""
    first, last = readings
    if (first["stop"] != "end" or first["end"] != "end" or last["end"] != "end"
            or last["stop"] not in ("limit", "end")):
        return ""
    # Select only a complete alternative line. Never delete a symbol from a
    # draft or splice a guessed prefix onto a failed or truncated decode.
    longer = first["primary"].strip()
    shorter = unwrapped(first["secondary"])
    close = re.search(r"(?:\\(?:Bigg|bigg|Big|big))?\s*\]$", longer)
    if (not close or longer[:close.start()].split() != shorter.split()
            or shorter.count("[") != 1 or "]" in shorter
            or not re.search(r"\[\s*[^+\-\s?]", shorter) or "?" in shorter):
        return ""
    tail = unwrapped(last["secondary"])
    if last["stop"] == "end" and last["primary"].split() != tail.split():
        return ""
    if (not re.match(r"^(?:\\q?quad\s*)*[+-]\s*[^+\-\s\]]", tail) or "?" in tail
            or tail.count("]") != 1 or "[" in tail
            or not re.search(r"\]\s*[,.;]?$", tail)):
        return ""
    if not paired_fences(primary, alternate, parts):
        return ""
    return continuation([shorter, tail])
