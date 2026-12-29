"""Reconstruct review-only scientific notation without executing TeX."""

import json
import re

from artifacts import ROOT, load_page
from fallback import intersects
from reconstruct import balanced, complete_relation, reconstruct


def rectangular(text):
    # Check each flat matrix or array. An OCR line break cannot silently
    # create an extra column, even when the enclosing braces still match.
    for match in re.finditer(r"\\begin\s*\{([bpvVB]?matrix|array)\}(.*?)\\end\s*\{\1\}", text, re.S):
        env, body = match.groups()
        if r"\begin" in body:
            return False
        expected = None
        if env == "array":
            columns = re.match(r"\s*\{([lcr|\s]+)\}", body)
            if not columns:
                return False
            expected = len(re.findall("[lcr]", columns[1]))
            body = body[columns.end():]
        rows = re.split(r"\\\\", body.strip())
        if not rows[-1].strip():
            rows.pop()
        if not rows:
            return False
        for row in rows:
            parts = re.split(r"(?<!\\)&", row)
            if expected is None:
                expected = len(parts)
            if len(parts) != expected or not row.strip():
                return False
    return True


def consistent(text):
    if not text or not balanced(text) or text.rstrip().endswith(("^", "_", "=", "&")):
        return False
    stack = []
    for token in re.finditer(r"\\(begin|end)\s*\{([^{}]+)\}|\\(left|right)\b", text):
        mode, environment, fence = token.groups()
        key = environment if mode else None
        if mode == "begin" or fence == "left":
            stack.append(key)
        elif not stack or stack.pop() != key:
            return False
    return not stack and rectangular(text)


def notation(raw, kind):
    grouped = re.search(r"\\(?:i{1,3}nt|oint|sum|prod|lim|bigcup|bigcap)(?![A-Za-z])", raw)
    text = reconstruct(raw, "display" if grouped else kind)
    if not consistent(text):
        return ""
    # Restore spaced operator names only inside explicit operator markup.
    text = re.sub(r"(\\operatorname\*?)\s*\{([A-Za-z ]+)\}",
                  lambda m: m[1]+"{"+m[2].replace(" ", "")+"}", text)
    if re.search(r"\\(?:text\w*|begin|operatorname|mathrm|mathit)\b", text):
        return text
    # Use compact scripts for atomic indices in indexed expressions, but
    # preserve grouped limits, symbolic powers and all multi-token exponents.
    # TeX control words end before '_' even though regex \b does not.
    if not grouped:
        text = re.sub(r"(?<!\\)_\{([0-9+-])\}", r"_\1", text)
        if re.search(r"(?<!\\)_[0-9+-]", text):
            text = re.sub(r"(?<!\\)\^\{([0-9])\}", r"^\1", text)
        text = re.sub(r"(?<!\\)\^\{\\prime\}", "'", text)
    return text


def aligned(lines):
    """Group complete equations; do not invent a relation or missing row."""
    if len(lines) < 2:
        return ""
    rows = []
    for line in lines:
        text = notation(line["raw"], "display")
        if not complete_relation(text) or "&" in text or r"\\" in text:
            return ""
        # Align at a top-level relation only. Nested conditions inside a
        # subscript, a fraction or a function argument are not row anchors.
        depth = 0
        for token in re.finditer(r"\\[a-zA-Z]+|\\.|[{}()\[\]=<>]", text):
            symbol = token.group()
            if symbol in ("{", "(", "[", r"\{"):
                depth += 1
            elif symbol in ("}", ")", "]", r"\}"):
                depth -= 1
            elif not depth and symbol in ("=", "<", ">", r"\leq", r"\geq", r"\approx"):
                rows.append(text[:token.start()] + "&" + text[token.start():])
                break
        else:
            return ""
    return r"\begin{aligned}" + r" \\ ".join(rows) + r"\end{aligned}"


def assemble(base, extra):
    if any(base[k] != extra[k] for k in ("digest", "fingerprint")):
        raise ValueError("Mismatched extension input")
    regions = base["regions"]
    drafts = [notation(raw, r["kind"]) if r["stop"] == "end" else ""
              for raw, r in zip(base["math"], regions, strict=True)]
    consumed = {r["parent"] for r in regions if "parent" in r}
    expected = {i for i, r in enumerate(regions) if r["stop"] == "limit"} - consumed
    for retry in extra["recovered"]:
        i = retry["index"]
        if i not in expected:
            raise ValueError("Duplicated retry or attempted replacement")
        expected.remove(i)
        if retry["method"] == "lines":
            left, previous, right, bottom = regions[i]["box"]
            if retry["stop"] != "end" or not 2 <= len(retry["lines"]) <= 12:
                raise ValueError("Incomplete multiline retry")
            for line in retry["lines"]:
                x, y, end, last = line["box"]
                if (x, end) != (left, right) or not previous <= y < last <= bottom:
                    raise ValueError("Overlapping or misplaced equation line")
                previous = last
            drafts[i] = aligned(retry["lines"])
        elif retry["method"] == "long":
            if retry["stop"] == "end":
                drafts[i] = notation(retry["raw"], regions[i]["kind"])
        else:
            raise ValueError("Unknown retry method")
    if expected:
        raise ValueError("Incomplete retries")
    occupied = [r["box"] for r in regions]
    if len(extra["wide"]) > 4:
        raise ValueError("Excess inline crops")
    for wide in extra["wide"]:
        if wide["kind"] != "inline" or any(intersects(wide["box"], box) for box in occupied):
            raise ValueError("Unexpected or overlapping inline crop")
        occupied.append(wide["box"])
        drafts.append(notation(wide["raw"], "inline") if wide["stop"] == "end" else "")
    return dict(base, extra=extra, latex=drafts, review_only=True)


def main():
    for group in ("old_scans_math", "arxiv_math"):
        target = ROOT / "scientific" / group
        target.mkdir(parents=True, exist_ok=True)
        paths = sorted((ROOT / "input" / group).glob("*.pdf.json"))
        if not paths:
            raise ValueError(f"No pages: {group}")
        for path in paths:
            page, key = load_page(path)
            base = json.loads((ROOT / "segmented" / group / path.name).read_bytes())
            if base["fingerprint"] != key or base["digest"] != page["digest"]:
                raise ValueError(f"Stale segmentation: {path}")
            extra = json.loads((ROOT / "extended" / group / path.name).read_bytes())
            result = assemble(base, extra)
            (target / path.name).write_text(json.dumps(result, indent=2, allow_nan=False) + "\n")
        print(group, len(paths), "pages")


if __name__ == "__main__":
    main()
