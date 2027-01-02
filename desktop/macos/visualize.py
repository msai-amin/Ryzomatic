"""Bounded, local book formula sampler. Source text is data, never Python or TeX code."""
import ast
import contextlib
import json
import math
import operator
import re
import sys
import unicodedata
from pathlib import Path

FUNCTIONS = {k: getattr(math, k) for k in
             ("sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "exp", "log", "log10", "sqrt")}
FUNCTIONS.update(abs=abs, ln=math.log)
BINARY = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
          ast.Div: operator.truediv, ast.Pow: math.pow}
POWERS = "⁰¹²³⁴⁵⁶⁷⁸⁹"
SUPERSCRIPT = str.maketrans(POWERS + "⁻", "0123456789-")
DISPLAY = str.maketrans("−–×·⋅÷", "--***/")
EQUATION = re.compile(r"(?<![\w.])(?:y|[a-z]\s*\(\s*([xt])\s*\))\s*:?=\s*(.+)", re.I)
INLINE = re.compile(r"\${1,2}([^$\n]+)\${1,2}|\\\((.+?)\\\)|\\\[(.+?)\\\]")
LABEL = re.compile(r"\s+(?:\((?:eq\.?\s*)?\d+(?:\.\d+)*[a-z]?\)|\[\d+\])$", re.I)
MATH_FONT = re.compile(r"[\U0001D400-\U0001D7FF\uFF01-\uFF5E]")
N = 480


def plain(text):
    # Normalize mathematical italics and full-width punctuation, but keep
    # superscript digits distinct: NFKC on the entire string would turn x² into x2.
    return MATH_FONT.sub(lambda m: unicodedata.normalize("NFKC", m[0]), text).translate(
        {0x200b: None, 0x2061: None, 0x2062: "*", 0x00ad: None, 0xa0: " "})


def normalize(formula):
    if not 0 < len(formula) <= 220:
        raise ValueError("Choose a formula of up to 220 characters.")
    expr = plain(formula).strip()
    wrapper = INLINE.fullmatch(expr)
    if wrapper:
        expr = next(filter(None,wrapper.groups())).strip()
    lhs = EQUATION.fullmatch(expr)
    if lhs:
        expr = lhs[2]
        if (lhs[1] or "").lower() == "t":
            if re.search(r"\bx\b", expr, re.I):
                raise ValueError("Use only one independent variable.")
            expr = re.sub(r"(?<![a-zA-Z])t(?![a-zA-Z])", "x", expr, flags=re.I)
    expr = expr.lower().replace("π", "pi").translate(DISPLAY)
    expr = re.sub(r"\\(?:left|right)\s*(?=[()|])", "", expr)
    expr = re.sub(r"\\(?:lvert|rvert|vert)\b", "|", expr)
    expr = re.sub(r"\|([^|]+)\|", r"abs(\1)", expr)
    expr = re.sub(r"\\(?:times|cdot)\b", "*", expr)
    expr = re.sub(r"\\(sin|cos|tan|ln|exp|log|pi|sinh|cosh|arcsin|arccos|arctan)\b", r"\1", expr)
    expr = re.sub(r"\barc(sin|cos|tan)\b", r"a\1", expr)
    expr = re.sub(r"\blog_\{?10\}?", "log10", expr)
    expr = re.sub(r"\\[,!;]", " ", expr)
    expr = re.sub(r"[⁻⁰¹²³⁴⁵⁶⁷⁸⁹]+", lambda m: "^(" + m[0].translate(SUPERSCRIPT) + ")", expr)
    for _ in range(8):
        prior = expr
        expr = re.sub(r"\\[dt]?frac\s*\{([^{}]+)\}\s*\{([^{}]+)\}", r"((\1)/(\2))", expr)
        expr = re.sub(r"\\sqrt\s*\{([^{}]+)\}", r"sqrt(\1)", expr)
        expr = re.sub(r"\^\s*\{([^{}]+)\}", r"^(\1)", expr)
        if expr == prior:
            break
    expr = re.sub(r"√\s*\(", "sqrt(", expr)
    expr = re.sub(r"√\s*(x|\d+(?:\.\d+)?)", r"sqrt(\1)", expr)
    # A positive integer power on a trig name applies to the result.
    # Never interpret inverse-function notation sin^-1 as a reciprocal.
    expr = re.sub(r"(sin|cos|tan)\s*\^\s*(?:\(([1-9])\)|([1-9]))\s*(\([^()]+\)|x\b(?!\s*\^))",
                  lambda m: "(" + m[1] + "(" + m[4] + "))^" + (m[2] or m[3]), expr)
    expr = re.sub(r"(?<![a-z])(sin|cos|tan|ln|log|log10|exp)\s+x\b(?!\s*\^)", r"\1(x)", expr)
    expr = re.sub(r"(?<!log10)(?<=\d)\s*(?=x|pi\b|[a-z]+\s*\(|\()", "*", expr)
    expr = re.sub(r"(\)|\bx|\bpi)\s*(?=\(|x\b|pi\b|[a-z]+\s*\()", r"\1*", expr)
    return expr.replace("^", "**").strip()


def function(formula):
    expr = normalize(formula)
    if not re.fullmatch(r"[a-z0-9.()+*/ \t-]{1,400}", expr):
        raise ValueError("Use a single real-valued expression in x.")
    try:
        tree = ast.parse(expr, mode="eval")
    except (SyntaxError, RecursionError) as exc:
        raise ValueError("Check the operators and parentheses.") from exc
    if sum(1 for _ in ast.walk(tree)) > 100:
        raise ValueError("This expression is too complex to plot.")

    # Construct a numeric operation tree from a positive list. No eval, imports,
    # arbitrary function calls, attribute access, objects or integer powers.
    def visit(node):
        if isinstance(node, ast.Constant) and type(node.value) in (float, int) and abs(node.value) <= 1e12:
            value = float(node.value)
            return lambda x: value
        if isinstance(node, ast.Name) and node.id in {"x", "pi", "e"}:
            if node.id == "x":
                return lambda x: x
            value = math.pi if node.id == "pi" else math.e
            return lambda x: value
        if isinstance(node, ast.BinOp) and type(node.op) in BINARY:
            op, a, b = BINARY[type(node.op)], visit(node.left), visit(node.right)
            return lambda x: op(a(x), b(x))
        if isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.USub, ast.UAdd)):
            child = visit(node.operand)
            return (lambda x: -child(x)) if isinstance(node.op, ast.USub) else child
        if (isinstance(node, ast.Call) and isinstance(node.func, ast.Name)
                and node.func.id in FUNCTIONS and len(node.args) == 1 and not node.keywords):
            fn, arg = FUNCTIONS[node.func.id], visit(node.args[0])
            return lambda x: fn(arg(x))
        raise ValueError("Use x, numbers, pi, e or a supported math function.")
    display = expr.replace("**", "^").replace("*", "·")
    superscript = str.maketrans("0123456789-", POWERS + "⁻")
    display = re.sub(r"\^\((-?\d+)\)(?!\^)|\^(-?\d+)(?![\d.e^])",
                     lambda m: (m[1] or m[2]).translate(superscript), display)
    return visit(tree.body), display


def formula_lines(source):
    lines = [s.strip() for s in plain(source[:24000]).splitlines()[:500]]
    i = 0
    while i < len(lines):
        line = lines[i]
        i += 1
        while line and len(line) <= 220 and i < len(lines) and lines[i]:
            tail = lines[i]
            if "=" in tail or not (line[-1] in "=+-−×*/÷^" or line.count("(") > line.count(")")
                                   or line.count("{") > line.count("}") or tail[0] in "+−×*/÷-"):
                break
            if tail[0] in "+−×*/÷-" and re.match(r"^.\s*[a-z]{3,}\s+[a-z]+",tail,re.I):
                break
            if line[-1] not in "=+-−×*/÷^({" and tail[0] in "+−×*/÷-":
                try:
                    function(line + " " + tail)
                except ValueError:
                    break
            line += " " + tail
            i += 1
        if line:
            yield line


def candidates(source):
    found = []
    for line in formula_lines(source):
        # Split only on explicit prose boundaries, never by repeatedly
        # shortening an unsupported expression until a fragment will parse.
        parts = INLINE.sub(lambda m: ";" + next(filter(None,m.groups())) + ";", line)
        for part in re.split(r";|[.,]\s+(?=[a-z])|\s+(?:and|or|versus)\s+(?=(?:y|[a-z]\s*\([xt]\))\s*=)", parts, flags=re.I):
            hit = EQUATION.search(part)
            value = (part[hit.start():] if hit else part).strip().rstrip(".,;")
            if not hit:
                value = re.sub(r"^.*?\b(?:plot|graph|function|curve|expression|evaluate)\s*:?\s+", "", value, flags=re.I)
                if not re.search(r"(?<![a-zA-Z])x(?![a-zA-Z])", value):
                    continue
            value = re.split(r"\s+(?:where|with|is|has|gives|describes|represents)\s+",value,maxsplit=1,flags=re.I)[0]
            value = LABEL.sub("",value).strip()
            if len(value) > 220 or value in found:
                continue
            try:
                _, expr = function(value)
                if hit or expr != "x":
                    found.append(value)
            except ValueError:
                continue
            if len(found) == 16:
                return found
    return found


def sample(formula, low, high):
    if not (-1e4 <= low < high <= 1e4 and high - low >= .001):
        raise ValueError("Choose an increasing x range between -10,000 and 10,000.")
    fn, expression = function(formula)

    def y(x):
        try:
            v = fn(x)
            return v if math.isfinite(v) and abs(v) <= 1e10 else None
        except (ValueError, ArithmeticError):
            return None

    step = (high - low) / N
    values, slopes, area = [], [], []
    total = 0.
    for i in range(N+1):
        x = low + i*step
        v = y(x)
        if v is not None and i and values[-1] is not None:
            # Don't connect samples across an asymptote between grid points.
            middle = y(x-step/2)
            a = values[-1]
            if middle is None or (a*v < 0 and (middle < min(a, v) or middle > max(a, v))):
                v = None
        h = step / 100
        left, right = y(x-h), y(x+h)
        slope = None
        if None not in (left, right, v):
            d1, d2 = (v-left)/h, (right-v)/h
            if abs(d1-d2) <= .01 * max(1, abs(d1), abs(d2)):
                slope = (d1+d2)/2
        if v is None:
            total = None
        elif i and total is not None:
            total += (values[-1]+v)*step/2
        values.append(v)
        slopes.append(slope)
        area.append(total)
    valid = sorted(v for v in values if v is not None)
    if len(valid) < 3:
        raise ValueError("No plottable real interval in this range.")
    lo, hi = min(valid[0], 0), max(valid[-1], 0)
    if hi == lo:
        lo, hi = -1, 1
    pad = .11*(hi-lo)
    return dict(expression=expression, low=low, high=high, bottom=lo-pad, top=hi+pad,
                values=values, slopes=slopes, area=area)


def main():
    request = json.load(sys.stdin)
    if request["action"] == "scan":
        return dict(formulas=candidates(request["text"]))
    if request["action"] == "figure":
        with contextlib.redirect_stdout(sys.stderr):
            sys.path.insert(0, str(Path(__file__).resolve().parent))
            from manim_scene import render_figure
            render_figure(request["text"])
        return dict(ready=True)
    data = sample(request["formula"], request["low"], request["high"])
    if request["action"] == "movie":
        with contextlib.redirect_stdout(sys.stderr):
            sys.path.insert(0, str(Path(__file__).resolve().parent))
            from manim_scene import render
            render(data, request["mode"])
        return dict(ready=True)
    return data


if __name__ == "__main__":
    try:
        print(json.dumps(main(), allow_nan=False))
    except ValueError as exc:
        print(json.dumps(dict(error=str(exc))))
    except Exception:
        # A failed scene can leave Manim's frame writer waiting indefinitely.
        # This one-shot worker has no persistent state; the parent owns cleanup.
        import os
        print(json.dumps(dict(error="Unable to render this visualization.")), flush=True)
        os._exit(1)
