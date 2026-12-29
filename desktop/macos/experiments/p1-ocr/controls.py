"""Synthetic crop-only sanity check. Never render OCR output or dataset strings."""

import argparse
import io
import json
import os

from PIL import Image, ImageOps

from artifacts import ROOT
from predict import Formula


EXPRESSIONS = (
    "x=5", "a+b=c", "y=2x+1", "a-b=c", "x+y=12",
    "E=mc^{2}", "a^{2}+b^{2}=c^{2}", "x_{1}+x_{2}=0", "f(x)=x^{3}", "y=x^{-1}",
    r"\alpha+\beta=\gamma", r"y=\sin x", r"\Delta x=0", r"\pi r^{2}", r"\theta=2\pi",
    r"\frac{1}{2}", r"\sqrt{x+1}", r"\frac{a+b}{c}", r"\sum_{i=1}^{n}i",
    r"\int_{0}^{1}x\,dx",
)


def main():
    os.environ["MPLCONFIGDIR"] = str((ROOT / "mpl").resolve())
    from matplotlib.mathtext import math_to_image

    parser = argparse.ArgumentParser()
    models = parser.add_mutually_exclusive_group()
    models.add_argument("--pp", action="store_true")
    models.add_argument("--mfr", action="store_true")
    args = parser.parse_args()
    if args.mfr:
        from specialist import MathRecognizer
        model = MathRecognizer()
    elif args.pp:
        from formula_net import FormulaNet
        model = FormulaNet()
    else:
        model = Formula()
    results = []
    for expression in EXPRESSIONS:
        png = io.BytesIO()
        math_to_image("$" + expression + "$", png, dpi=240, format="png")
        image = ImageOps.expand(Image.open(png).convert("RGB"), border=12, fill="white")
        if args.pp or args.mfr:
            output = model.decode(image)[0]
        else:
            output = model(image, {"regions": [(0, 0, *image.size)]})["math"][0]
        exact = "".join(output.split()) == "".join(expression.split())
        results.append(dict(expression=expression, output=output, exact=exact))
    path = ROOT / ("controls-mfr.json" if args.mfr else "controls-pp.json" if args.pp else "controls.json")
    path.write_text(json.dumps(results, indent=2) + "\n")
    print("Synthetic exact:", sum(r["exact"] for r in results), "of", len(results))


if __name__ == "__main__":
    main()
