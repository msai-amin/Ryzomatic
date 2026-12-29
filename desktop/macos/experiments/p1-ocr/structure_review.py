"""Assemble inert, review-only LaTeX. A failed component withholds the whole display."""

import json
import re

import numpy as np
from PIL import Image

from artifacts import ROOT, load_page
from display_structure import plan, runs
from math_review import review
from scientific import aligned, consistent, notation


def equals_sign(crop):
    ink = np.asarray(crop) < 165
    strokes = runs(ink.any(axis=1))
    if len(strokes) != 2:
        return False
    (a, b), (c, d) = strokes
    width = int(ink.any(axis=0).sum())
    if width < 12 or max(b-a, d-c) > width/4 or not 1 <= c-b < width/2:
        return False
    return all(ink[y:z].sum(axis=1).max() >= .9*width for y, z in strokes)


def delimiters(text):
    pairs = {"(": ")", "[": "]", r"\{": r"\}"}
    stack = []
    for symbol in re.findall(r"\\.|[()\[\]]", text):
        if symbol in pairs:
            stack.append(pairs[symbol])
        elif symbol in pairs.values() and (not stack or stack.pop() != symbol):
            return False
    return not stack


def continuation(lines):
    if not 2 <= len(lines) <= 6:
        return ""
    clean = []
    for raw in lines:
        text = re.sub(r"^(?:\\(?:q?quad)\s*)+", "", raw.strip())
        text = notation(text, "display")
        if not text or r"\begin" in text or r"\\" in text or "&" in text:
            return ""
        if clean:
            if clean[-1].endswith((r"\mapsto", r"\to", r"\rightarrow")):
                if not text.startswith(("(", r"\left(", r"\left (")):
                    return ""
            elif not re.match(r"^(?:\\left\s*\.\s*)?[+-]", text):
                return ""
        clean.append(text)
    result = " ".join(clean)
    if (not delimiters(result) or not consistent(result) or result.endswith(("+", "-", r"\mapsto"))
            or not re.search(r"=|\\(?:mapsto|to|rightarrow)\b", result)):
        return ""
    return result


def reconstruct(image, layout, readings):
    items = list(zip(layout["parts"], readings, strict=True))
    if layout["method"] == "systems":
        left, right = [], []
        connector = None
        for part, reading in items:
            if part["role"] == "word":
                words = reading["words"]
                if len(words) != 1 or words[0][0] not in ("or", "and") or not 80 <= words[0][1] <= 100:
                    return ""
                connector = words[0][0]
            else:
                if reading["stop"] != "end":
                    return ""
                rows = left if part["role"] == "left" else right
                rows.append({"raw": reading["primary"]})
        a, b = aligned(left), aligned(right)
        if not a or not b or not connector:
            return ""
        return a + r"\quad\text{" + connector + r"}\quad" + b
    if layout["method"] == "determinants":
        size = layout["size"]
        blocks, cells = [], []
        for part, reading in items:
            if part["role"] == "operator":
                if cells or not blocks:
                    return ""
                if equals_sign(image.crop(part["box"])):
                    blocks.append("=")
                elif (reading["stop"] == reading["end"] == "end"
                      and reading["primary"] == reading["secondary"] in (r"\pm", r"\mp", "+", "-")):
                    blocks.append(reading["primary"])
                else:
                    return ""
                continue
            # Use one decoder for every entry; do not choose per symbol.
            text = notation(reading["secondary"], "display") if reading["end"] == "end" else ""
            if (not text or not delimiters(text) or re.search(r"[&=?]|\\\\|\\begin", text)):
                return ""
            cells.append(text)
            if len(cells) == size*size:
                rows = [" & ".join(cells[i:i+size]) for i in range(0, len(cells), size)]
                blocks.append(r"\begin{vmatrix}" + r" \\ ".join(rows) + r"\end{vmatrix}")
                cells = []
        return " ".join(blocks) if not cells and len(blocks) % 2 else ""
    if layout["method"] == "continuation":
        lines = []
        for _, reading in items:
            if reading["stop"] == "end" and reading["primary"]:
                lines.append(reading["primary"])
            elif lines and reading["end"] == "end":
                lines.append(reading["secondary"])
            else:
                return ""
        return continuation(lines)
    return ""


def recover(pdf, retry_multiline=None):
    path = ROOT / "input" / (pdf+".json")
    page, key = load_page(path)
    base, run, before = review(pdf)
    image = Image.open(path.with_suffix(".png")).convert("L")
    saved = json.loads((ROOT/"structure-math"/(pdf+".json")).read_bytes())
    if (saved["digest"] != page["digest"] or saved["fingerprint"] != key or not saved["review_only"]
            or saved["plans"] != plan(image, base, run, before)):
        raise ValueError(f"Changed display structure: {pdf}")
    after = before.copy()
    attempts = []
    alternate = None
    for layout, readings in zip(saved["plans"], saved["readings"], strict=True):
        index = layout["index"]
        text = reconstruct(image, layout, readings)
        method = layout["method"]
        if retry_multiline and not text and method == "continuation":
            from independent_cells import render

            if alternate is None:
                alternate = render(pdf, image.size)
            text = retry_multiline(layout, readings, image, alternate)
            if text:
                method = "paired-fences"
        if after[index] or (text and not consistent(text)):
            raise ValueError(f"Invalid replacement: {pdf}")
        after[index] = text
        attempts.append(dict(pdf=pdf, index=index, method=method, latex=text,
                             box=base["regions"][index]["box"]))
    return before, after, attempts
