"""Bounded, local book formula sampler. Source text is data, never Python or TeX code."""
import ast
import contextlib
import json
import math
import operator
import re
import sys
from pathlib import Path

FUNCTIONS = {k: getattr(math, k) for k in
             ("sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "exp", "log", "log10", "sqrt")}
FUNCTIONS.update(abs=abs, ln=math.log)
BINARY = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
          ast.Div: operator.truediv, ast.Pow: math.pow}
POWERS = "⁰¹²³⁴⁵⁶⁷⁸⁹"
SUPERSCRIPT = str.maketrans(POWERS + "⁻", "0123456789-")
DISPLAY = str.maketrans("−–×·⋅÷", "--***/")
EQUATION = re.compile(r"(?<![\w.])(?:y|[a-zA-Z]\s*\(\s*([xt])\s*\))\s*=\s*(.+)", re.I)
N = 480


def normalize(formula):
    if not 0 < len(formula) <= 220:
        raise ValueError("Choose a formula of up to 220 characters.")
    expr = formula.strip().strip("$").strip()
    lhs = EQUATION.fullmatch(expr)
    if lhs:
        expr = lhs[2]
        if (lhs[1] or "").lower() == "t":
            if re.search(r"\bx\b", expr, re.I):
                raise ValueError("Use only one independent variable.")
            expr = re.sub(r"(?<![a-zA-Z])t\b", "x", expr, flags=re.I)
    expr = expr.lower().replace("π", "pi").translate(DISPLAY)
    expr = re.sub(r"\\(?:left|right)(?=[()])", "", expr)
    expr = re.sub(r"\\(?:times|cdot)\b", "*", expr)
    expr = re.sub(r"\\(sin|cos|tan|ln|exp|log|pi)\b", r"\1", expr)
    expr = re.sub(r"\\[,!;]", " ", expr)
    expr = re.sub(r"[⁻⁰¹²³⁴⁵⁶⁷⁸⁹]+", lambda m: "^(" + m[0].translate(SUPERSCRIPT) + ")", expr)
    for _ in range(8):
        prior = expr
        expr = re.sub(r"\\(?:d?frac)\s*\{([^{}]+)\}\s*\{([^{}]+)\}", r"((\1)/(\2))", expr)
        expr = re.sub(r"\\sqrt\s*\{([^{}]+)\}", r"sqrt(\1)", expr)
        expr = re.sub(r"\^\s*\{([^{}]+)\}", r"^(\1)", expr)
        if expr == prior:
            break
    expr = re.sub(r"√\s*\(", "sqrt(", expr)
    expr = re.sub(r"√\s*(x|\d+(?:\.\d+)?)", r"sqrt(\1)", expr)
    expr = re.sub(r"\b(sin|cos|tan|ln|log|exp)\s+x\b(?!\s*\^)", r"\1(x)", expr)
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


def candidates(source):
    found = []
    # PDFKit can place the baseline after a raised power on a new line.
    # Join only an operator continuation; don't absorb a subsequent equation.
    lines = source[:24000].splitlines()[:500]
    for i, line in enumerate(lines):
        line = line.strip()
        if not line:
            continue
        while i + 1 < len(lines) and line[-1] in POWERS and len(line) <= 220:
            continuation = lines[i+1].strip()
            if not re.match(r"^[+\-−×*/÷]", continuation) or "=" in continuation:
                break
            try:
                function(line + " " + continuation)
            except ValueError:
                break
            line += " " + continuation
            i += 1
            lines[i] = ""
        options = re.findall(r"\${1,2}([^$\n]+)\${1,2}|\\\((.+?)\\\)|\\\[(.+?)\\\]", line)
        parts = [next(filter(bool, group)) for group in options] if options else re.split(r";\s*", line)
        for part in parts:
            hit = EQUATION.search(part)
            value = (part[hit.start():] if hit else part).strip().rstrip(".,;")
            if hit:
                value = re.split(r"\.\s+[A-Z]|,\s+(?:where|for|with)\b", value, maxsplit=1)[0]
            if not hit and not re.search(r"(?<![a-zA-Z])x(?![a-zA-Z])", value, re.I):
                continue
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
