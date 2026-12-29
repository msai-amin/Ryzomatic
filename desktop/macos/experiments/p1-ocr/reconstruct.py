"""Lexical cleanup for review drafts only. Never render model output."""

import argparse
import json
import re

from artifacts import ROOT, load_page


def balanced(text):
    depth = 0
    for token in re.findall(r"\\.|[{}]", text):
        if token == "{":
            depth += 1
        if token == "}":
            depth -= 1
        if depth < 0:
            return False
    return depth == 0


def complete_relation(text):
    if not balanced(text) or re.search(r"\\(?:begin|end|over|frac)\s*$|\\(?:begin|end)\s*\{", text):
        return False
    parts = re.split(r"[=<>]|\\(?:leq|geq|approx)\b", text)
    return len(parts) >= 2 and all(part.strip() and part.strip()[0] not in "+*/^_"
                                   and part.strip()[-1] not in "+-*/^_" for part in parts)


def reconstruct(text, kind):
    text = text.strip()
    if not text or not balanced(text) or re.search(r"\\(?:input|include|write|read|def|catcode|csname)\b", text):
        return ""
    # OCR often includes sentence punctuation. Retain escaped punctuation,
    # ellipses, decimal points and delimiters inside groups.
    text = re.sub(r"(?<=[A-Za-z0-9})\]])\s*[,;.]$", "", text)
    if re.search(r"\\(?:text\w*|operatorname|begin)\b", text):
        return text
    if kind == "inline":
        # Compact only single-token indices. Retain the extent of powers
        # and every multi-token group, including negative exponents.
        text = re.sub(r"(?<!\\)_\s*\{\s*([a-zA-Z0-9])\s*\}", r"_\1", text)
        text = re.sub(r"(?<!\\)\^\s*\{\s*\\prime\s*\}", "'", text)
    # Only tighten grouping syntax. Never join a control word to the next
    # letter, collapse explicit TeX spaces or change a numeric literal.
    text = re.sub(r"(?<!\\)\s+([_^}])", r"\1", text)
    text = re.sub(r"(?<!\\)([{_^])\s+", r"\1", text)
    text = re.sub(r"(\\(?:d?frac|tfrac|sqrt|math\w+))\s+\{", r"\1{", text)
    return re.sub(r"(?<!\\)\}\s+\{", "}{", text)


def review_drafts(result):
    return [reconstruct(raw, region["kind"]) if region["stop"] == "end" else ""
            for raw, region in zip(result["math"], result["regions"], strict=True)]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    # Keep the original hypothesis and source crop for review. No annotations
    # are available to the reconstruction step, and no TeX is executed.
    for group in ("old_scans_math", "arxiv_math"):
        target = ROOT / "drafts" / group
        target.mkdir(parents=True, exist_ok=True)
        files = sorted((ROOT / "input" / group).glob("*.pdf.json"))
        if not files:
            raise ValueError(f"No exported pages: {group}")
        for path in files:
            page, fingerprint = load_page(path)
            result = json.loads((ROOT / "segmented" / group / path.name).read_bytes())
            if result["fingerprint"] != fingerprint or result["digest"] != page["digest"]:
                raise ValueError(f"Wrong input: {path}")
            review = dict(result, latex=review_drafts(result), review_only=True)
            if args.only_new and (target / path.name).exists():
                if json.loads((target / path.name).read_bytes()) != review:
                    raise ValueError(f"Prior drafts changed: {path}")
                continue
            (target / path.name).write_text(json.dumps(review, indent=2, allow_nan=False) + "\n")
        print(group, len(files), "pages")


if __name__ == "__main__":
    main()
