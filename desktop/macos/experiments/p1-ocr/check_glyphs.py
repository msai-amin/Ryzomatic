"""Check reviewed literals without loading any recognition output."""

import hashlib
import json
import re
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path


def glyphs(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError("Changed PDF")
    info = subprocess.check_output(["pdfinfo", str(path)], text=True, timeout=20)
    size = re.search(r"^Page size:\s+([\d.]+) x ([\d.]+) pts", info, re.MULTILINE)
    if not size:
        raise ValueError("Missing page dimensions")
    scale = 1300/max(map(float, size.groups()))
    raw = subprocess.check_output([
        "gs", "-q", "-dSAFER", "-dBATCH", "-dNOPAUSE", "-sDEVICE=txtwrite",
        "-dTextFormat=0", "-sOutputFile=-", str(path)
    ], timeout=30)
    # Some source fonts emit invalid XML controls. Keep a visible sentinel
    # so invalid glyphs inside a reviewed cell fail the comparison.
    page = ET.fromstring(re.sub(rb"&#x[0-8];", b"&#xfffd;", raw))
    for glyph in page.iter("char"):
        l, y, r, _ = map(float, glyph.attrib["bbox"].split())
        yield (l+r)*scale/2, y*scale, glyph.attrib["c"]


def check():
    data = Path(".build/930/independent/natural")
    source = Path(__file__).with_name("natural-review.json").read_bytes()
    review = json.loads(Path(__file__).with_name("natural-adjudication.json").read_bytes())
    if hashlib.sha256(source).hexdigest() != review["reference"]:
        raise ValueError("Edited reference")
    pages = {row["digest"]: row for row in json.loads(source)}
    for item in review["entries"]:
        row, col = item["row"]-1, item["column"]-1
        page = pages[item["digest"]]
        l, t, r, b = page["bounds"]
        edges = [l, *page["cuts"], r]
        centers = page["centers"]
        top = (centers[row-1]+centers[row])/2 if row else t
        end = (centers[row]+centers[row+1])/2 if row+1 < len(centers) else b
        chars = [(x, c) for x, y, c in glyphs(data/page["pdf"], page["digest"])
                 if edges[col] <= x < edges[col+1] and top <= y < end]
        text = "".join(c for _, c in sorted(chars)).strip()
        expected = item["reading"]
        if isinstance(expected, dict):
            match = hashlib.sha256(text.encode()).hexdigest() == expected["sha256"]
        else:
            # Ghostscript retains advances without inserting space glyphs.
            # Typography and spacing are checked on the printed crop separately.
            match = text.replace("\u2019\u2019", "\u201d").replace(" ", "") == expected.replace(" ", "")
        if not match:
            raise ValueError(f"Glyph conflict: {page['pdf']} row {row+1} column {col+1}")
        print("PASS source glyphs", page["pdf"][:6], row+1, col+1)


if __name__ == "__main__":
    check()
