"""Check frozen visual judgments against the exact source and proposed grid."""

import argparse
import hashlib
import json
import subprocess
from collections import Counter
from pathlib import Path

from PIL import Image

from artifacts import ROOT, load_page
from fallback import additions
from score import DATA, evidence, splits
from verify_cells import checked_tables

STATUS = {
    "E": "verified", "D": "typography", "X": "wrong_text", "P": "wrong_column",
    "F": "fragment", "U": "uncertain", "R": "wrong_row",
}


def fingerprint(digest, grid):
    data = json.dumps([digest, grid], separators=(",", ":"), sort_keys=True)
    return hashlib.sha256(data.encode()).hexdigest()


def judgments(grid, rows):
    for r, (cells, verdicts) in enumerate(zip(grid, rows, strict=True), 1):
        for c, (cell, code) in enumerate(zip(cells, verdicts, strict=True), 1):
            if cell is None and code == ".":
                continue
            if cell is None or code not in STATUS:
                raise ValueError(f"Missing or misplaced judgment at row {r}, column {c}")
            yield {"row": r, "column": c, "status": STATUS[code], "token": cell}


def render(pdf, box, destination):
    """Render the original PDF with Poppler, not the recognizer's bitmap."""
    with Image.open(ROOT / "input" / (pdf + ".png")) as image:
        width, height = image.size
    x0, y0, x1, y1 = box
    scale = min(2.5, 2200 / (x1 - x0 + 140))
    x, y = max(0, x0 - 70), max(0, y0 - 70)
    destination.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        "pdftoppm", "-scale-dimension-before-rotation", "-cropbox", "-singlefile",
        "-scale-to-x", str(round(scale * width)), "-scale-to-y", str(round(scale * height)),
        "-x", str(round(scale * x)), "-y", str(round(scale * y)),
        "-W", str(round(scale * (x1 + 70 - x))), "-H", str(round(scale * (y1 + 70 - y))),
        "-png", str(DATA / pdf), str(destination),
    ], check=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="Block automatic promotion on any unverified cell")
    parser.add_argument("--render", action="store_true", help="Render source tables with pdftoppm")
    parser.add_argument("--extended", action="store_true", help="Include cell verification and all table pages")
    args = parser.parse_args()
    reviews = json.loads(Path(__file__).with_name("review.json").read_bytes())
    if not args.extended:
        reviews = [r for r in reviews if not r.get("extended")]
    by_id = {r["fingerprint"]: r for r in reviews}
    if len(by_id) != len(reviews):
        raise ValueError("Duplicate audit record")
    results = []
    totals = {"prior": Counter(), "holdout": Counter()}
    filtered = {"corroborated": Counter(), "index_preview": Counter(), "withheld": Counter()}
    for name, pages in splits(True, True, args.extended).items():
        if not name.startswith("tables-"):
            continue
        for pdf, _ in pages:
            path = ROOT / "input" / (pdf + ".json")
            page, key = load_page(path)
            baseline = json.loads(path.with_suffix(".native").read_bytes())
            pred = json.loads((ROOT / "predictions" / (pdf + ".json")).read_bytes())
            digest = hashlib.sha256((DATA / pdf).read_bytes()).hexdigest()
            if key != pred["fingerprint"] or any(p["digest"] != digest for p in (baseline, pred, page)):
                raise ValueError(f"Changed input: {pdf}")
            proposals = additions(baseline["grids"], pred["grids"], pred["detections"])
            checks = checked_tables(pdf, key, digest, proposals) if args.extended else None
            for index, grid in enumerate(proposals):
                evidence(page, [grid], True)
                ident = fingerprint(digest, grid)
                if args.render:
                    bounds = pred["detections"][pred["grids"].index(grid)]
                    render(pdf, bounds, ROOT / "source-tables" / ident)
                record = by_id.pop(ident, None)
                if not record or record["pdf"] != pdf:
                    raise ValueError(f"Unreviewed proposal: {pdf}")
                cells = list(judgments(grid, record["rows"]))
                if checks is not None:
                    table = checks[index]
                    for cell in cells:
                        i, j = cell["row"]-1, cell["column"]-1
                        decision = table["checks"][i][j]
                        cell["decision"] = decision
                        cell["index_preview"] = table["masked"][i][j] is not None
                        if decision["reason"] == "corroborated":
                            filtered["corroborated"][cell["status"]] += 1
                        tier = "index_preview" if cell["index_preview"] else "withheld"
                        filtered[tier][cell["status"]] += 1
                cohort = {"tables-holdout": "holdout", "tables-validation": "additional",
                          "tables-remaining": "additional"}.get(name, "prior")
                totals.setdefault(cohort, Counter()).update(c["status"] for c in cells)
                results.append(dict(record, split=name, cells=cells))
    if by_id or not results:
        raise ValueError("Not all reviewed grids are present")
    report = dict(totals=totals, grids=results)
    if args.extended:
        report["filtered"] = filtered
        print(json.dumps(filtered, indent=2))
    destination = "cell-audit-extended.json" if args.extended else "cell-audit.json"
    (ROOT / destination).write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(totals, indent=2))
    if args.check and args.extended:
        for tier in ("corroborated", "index_preview"):
            if not filtered[tier] or filtered[tier].total() != filtered[tier]["verified"]:
                raise SystemExit(f"Unvalidated {tier}")
        if filtered["withheld"]["verified"]:
            raise SystemExit("Verified cells withheld: review coverage before promotion")
        return
    if args.check and any(s.total() != s["verified"] for s in totals.values()):
        raise SystemExit("Unverified cells remain: review only")


if __name__ == "__main__":
    main()
