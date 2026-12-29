"""Render the pinned input pages. No text or annotation export."""

import hashlib
import json
import sys

from PIL import Image

from artifacts import ROOT, load_page
from independent_cells import render


def stage(path):
    scan, key = load_page(path)
    source = path.relative_to(ROOT/"input").with_suffix("")
    pdf = ROOT.parent/"independent"/source
    if hashlib.sha256(pdf.read_bytes()).hexdigest() != scan["digest"]:
        raise ValueError("Changed PDF")
    dest = ROOT/"raster-only"/path.with_suffix(".png").name
    dest.parent.mkdir(exist_ok=True)
    with Image.open(path.with_suffix(".png")) as image:
        render(str(source), image.size).save(dest)
    stamp = dict(fingerprint=key, raster=hashlib.sha256(dest.read_bytes()).hexdigest())
    dest.with_suffix(".stamp").write_text(json.dumps(stamp)+"\n")


def independent(path, key):
    dest = ROOT/"raster-only"/path.with_suffix(".png").name
    stamp = json.loads(dest.with_suffix(".stamp").read_bytes())
    if stamp != dict(fingerprint=key, raster=hashlib.sha256(dest.read_bytes()).hexdigest()):
        raise ValueError("Mismatched independent raster")
    return Image.open(dest).convert("L")


if __name__ == "__main__":
    for path in sorted((ROOT/"input"/"natural").glob("*.pdf.json")):
        stage(path)
    if "--tables" in sys.argv or "--all-tables" in sys.argv:
        from checkpoint import cohorts
        from context_cells import process

        for name, pages in cohorts().items():
            if name.startswith("tables-"):
                for pdf, _ in pages:
                    if "--all-tables" in sys.argv:
                        proposal = json.loads((ROOT/"predictions"/(pdf+".json")).read_bytes())
                        if not any(proposal["grids"]):
                            continue
                    elif not process(pdf, replay=True):
                        continue
                    stage(ROOT/"input"/(pdf+".json"))
