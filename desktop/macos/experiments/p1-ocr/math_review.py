"""Validate and reconstruct a single review draft per disjoint math region."""

import hashlib
import json
import re

from PIL import Image

from artifacts import ROOT, load_page
from reconstruct import balanced
from scientific import consistent, notation
from specialist import candidates


def compact(text):
    # Eliminate a one-cell layout wrapper, never matrix columns or rows.
    array = re.fullmatch(r"\\begin\s*\{array\}\s*\{[lcr]\}\s*\{(.+)\}\s*\\end\s*\{array\}", text)
    if array and not any(t in array[1] for t in ("&", r"\\", r"\begin")) and balanced(array[1]):
        inner = notation(array[1], "display")
        if inner:
            text = inner
    if re.search(r"\\(?:begin|text\w*|i{1,3}nt|oint|sum|prod|lim|bigcup|bigcap)(?![a-zA-Z])", text):
        return text
    # An atomic letter has exactly the same scope in a script without
    # braces. Keep compound indices, protected limits and powers intact.
    text = re.sub(r"(?<!\\)_\{([a-zA-Z])\}", r"_\1", text)
    text = re.sub(r"\\operatorname\{(sin|cos|tan|log|ln|exp|max|min|det|gcd)\}(?![A-Za-z])", r"\\\1", text)
    return text


def reconstruct_page(base, attempt):
    if not base["review_only"] or not attempt["review_only"]:
        raise ValueError("Not a review artifact")
    width, height = attempt["size"]
    expected = candidates(base, attempt["proposals"], width)
    drafts = base["latex"].copy()
    for region, row in zip(expected, attempt["drafts"], strict=True):
        if region != {k: v for k, v in row.items() if k not in ("raw", "stop")}:
            raise ValueError("Changed specialist crop or retry")
        x, y, right, bottom = region["box"]
        if not (0 <= x < right <= width and 0 <= y < bottom <= height):
            raise ValueError("Out-of-page crop")
        if row["stop"] not in ("end", "blank", "limit", "unknown") or (row["stop"] != "end" and row["raw"]):
            raise ValueError("Incomplete specialist output")
        text = compact(notation(row["raw"], region["kind"]))
        if not consistent(text) or "?" in text or "\ufffd" in text:
            text = ""
        if "index" in region:
            drafts[region["index"]] = text
        else:
            drafts.append(text)
    return drafts


def review(pdf):
    path = ROOT / "input" / (pdf+".json")
    page, key = load_page(path)
    raw = (ROOT / "scientific" / (pdf+".json")).read_bytes()
    base = json.loads(raw)
    attempt = json.loads((ROOT / "specialist" / (pdf+".json")).read_bytes())
    with Image.open(path.with_suffix(".png")) as image:
        if (base["fingerprint"] != key or base["digest"] != page["digest"]
                or attempt["source"] != hashlib.sha256(raw).hexdigest() or list(image.size) != attempt["size"]):
            raise ValueError(f"Changed specialist input: {pdf}")
    return base, attempt, reconstruct_page(base, attempt)
