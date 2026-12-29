"""Run the frozen recognizers on new images, without loading the reference data."""

import hashlib
import json

from PIL import Image

from artifacts import ROOT, load_page
from display_structure import decode, plan
from extend import extend
from formula_net import Detector, FormulaNet
from math_review import reconstruct_page
from scientific import assemble
from segments import supplement
from specialist import MathRecognizer, candidates


def write(stage, path, value):
    dest = ROOT/stage/"math-blind"/path.name
    dest.parent.mkdir(parents=True, exist_ok=True)
    raw = json.dumps(value, allow_nan=False, indent=2).encode()
    dest.write_bytes(raw)
    return hashlib.sha256(raw).hexdigest()


def predict(path, detector, primary, secondary):
    page, key = load_page(path)
    image = Image.open(path.with_suffix(".png")).convert("RGB")
    proposals = detector(image)
    # Share one detection pass, but keep the display stop reasons separate
    # from the original proposals used for the specialist's inline crops.
    regions, math = [], []
    for proposal in proposals:
        if proposal["kind"] == "display":
            text, stop = primary.decode(image.crop(proposal["box"]))
            regions.append(dict(proposal, stop=stop))
            math.append(text)
    base = dict(digest=page["digest"], fingerprint=key, regions=regions, math=math)
    base["regions"], base["math"] = supplement(image, base, lambda _: proposals, primary)
    extra = extend(image, base, lambda _: proposals, primary)
    scientific = assemble(base, dict(extra, digest=page["digest"], fingerprint=key))
    source = write("scientific", path, scientific)
    drafts = []
    for region in candidates(scientific, proposals, image.width):
        text, stop = secondary.decode(image.crop(region["box"]))
        drafts.append(dict(region, raw=text, stop=stop))
    attempt = dict(source=source, review_only=True, size=image.size, proposals=proposals, drafts=drafts)
    write("specialist", path, attempt)
    gray = image.convert("L")
    plans = plan(gray, scientific, attempt, reconstruct_page(scientific, attempt))
    readings = [[decode(gray, item, primary, secondary) for item in p["parts"]] for p in plans]
    write("structure-math", path, dict(digest=page["digest"], fingerprint=key,
                                      plans=plans, readings=readings, review_only=True))


if __name__ == "__main__":
    paths = sorted((ROOT/"input"/"math-blind").glob("*.pdf.json"))
    if len(paths) != 57:
        raise ValueError("Expected all 57 exported holdout pages")
    models = Detector(), FormulaNet(), MathRecognizer()
    for i, path in enumerate(paths, 1):
        predict(path, *models)
        print(i, path.stem, flush=True)
