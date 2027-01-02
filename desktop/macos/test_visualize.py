"""Offline formula parsing and plot contracts. No Manim install needed."""
import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from visualize import candidates, function, sample


class Visualization(unittest.TestCase):
    def test_equations_in_running_text(self):
        self.assertEqual(candidates("Here 𝑓(𝑥) = sin(𝑥) and g(x) = cos(x)."), ["f(x) = sin(x)", "g(x) = cos(x)"])
        self.assertEqual(candidates("The function x² + 2x is shown."), ["x² + 2x"])
        self.assertEqual(candidates("y = -2x +\n3"), ["y = -2x + 3"])
        self.assertEqual(candidates("We plot y = x² + 1 (3.4)"), ["y = x² + 1"])
        self.assertEqual(candidates(r"Use $y = \sqrt{x}$; h(t) = 2t² [4]"), [r"y = \sqrt{x}", "h(t) = 2t²"])
        self.assertEqual(candidates("y = x + unknown\nx² + z\nf(x) = x /"), [])

    def test_formula_values(self):
        for formula, expected in [("𝑓(𝑥) = 𝑥² + 1",5), ("y = |x − 4|",2),
                                  ("sin²(x) + cos²(x)",1), (r"\(\tfrac{x^2}{2}\)",2),
                                  ("h(t) = 2t²",8), (r"\sin^{2}(x)",math.sin(2)**2)]:
            with self.subTest(formula=formula):
                self.assertAlmostEqual(function(formula)[0](2),expected)

    def test_source_order_and_de_duplication(self):
        source = "In this section f(x) = x². Next we see:\n" + r"$y = \sqrt{x}$" + "\nf(x) = x²\ng(t) = sin(2t)"
        self.assertEqual(candidates(source), ["f(x) = x²", r"y = \sqrt{x}", "g(t) = sin(2t)"])
        self.assertEqual(candidates("Words only.\nVoltage = time\nx + unknown\nx"), [])

    def test_paper_notation(self):
        for formula, expected in [
            ("f(x) = −2x² + 1", -7), ("3(x+1)(x-1)", 9), ("πx", 2*math.pi),
            ("y=√(x+2)", 2), (r"\frac{x^{2}}{\sqrt{x+2}}", 2),
            ("g(t) = sin(2t)", math.sin(4)), ("log10(x)", math.log10(2)),
            ("x⁻²", .25), (r"\sin\left(x\right)", math.sin(2))]:
            with self.subTest(formula=formula):
                self.assertAlmostEqual(function(formula)[0](2), expected)

    def test_pdfkit_power_continuation(self):
        self.assertEqual(candidates("f(x) = x³\n− 6x\ny = x²\n+ 2x²\n- 1"),
                         ["f(x) = x³ − 6x", "y = x² + 2x² - 1"])
        self.assertEqual(candidates("y = x²\n- a caption\ny = sin(x)"), ["y = x²", "y = sin(x)"])

    def test_no_executable_or_ambiguous_input(self):
        for text in ["__import__('os')", "x.__class__", "open(x)", "x[0]", "1 if x else 2",
                     "x//2", "cos(x,2)", "[x]", "x**(1e500)", "x+"*120+"x", "sin x^2",
                     "a*x+b", "sin(x) = x", r"\input{other}", "x # text"]:
            with self.subTest(formula=text), self.assertRaises(ValueError):
                function(text)

    def test_numerical_probe(self):
        data = sample("f(x)=x²", 0, 3)
        self.assertAlmostEqual(data["area"][-1], 9, places=4)
        self.assertAlmostEqual(data["slopes"][-1], 6)
        self.assertAlmostEqual(data["values"][-1], 9)
        self.assertIn("²", data["expression"])
        self.assertAlmostEqual(sample("x", -2, 2)["area"][-1], 0)
        self.assertIsNone(sample("abs(x)", -2, 2)["slopes"][240])

    def test_disconnected_domains(self):
        for formula in ["1/x", "1/(x-0.011)", "tan(x)"]:
            data = sample(formula, -2, 2)
            self.assertIn(None, data["values"])
            self.assertIsNone(data["area"][-1])
        self.assertIsNone(sample("sqrt(x)", -4, 4)["values"][0])
        with self.assertRaises(ValueError):
            sample("sqrt(x)", -4, -1)

    def test_limits(self):
        for lo, hi in [(0, 0), (2, -2), (-1e5, 1), (0, math.inf)]:
            with self.assertRaises(ValueError):
                sample("x", lo, hi)
        self.assertEqual(len(candidates("\n".join(f"y = x + {i}" for i in range(100)))), 16)


if __name__ == "__main__":
    unittest.main()
