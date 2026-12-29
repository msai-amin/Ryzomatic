import hashlib
import unittest

import numpy as np

from modern import serialize
from natural import score_positions
from open_layout import distinct_rows, pair_region, tracks


class ModernMathTests(unittest.TestCase):
    def test_one_cell_array_is_not_a_matrix(self):
        self.assertEqual(serialize(r"\begin{array} { c } { a + \frac {1} {b} } \end{array}"),
                         r"a + \frac{1}{b}")
        for text in (r"\begin{array}{r}{a & b}\end{array}",
                     r"\begin{array}{r}{a \\ b}\end{array}",
                     r"\begin{array}{lc}{a}\end{array}",
                     r"\begin{array}{r}{\input{file}}\end{array}",
                     r"\begin{array}{l}{z.}\end{array}"):
            self.assertEqual(serialize(text), text)

    def test_control_word_boundaries_and_scope(self):
        self.assertEqual(serialize(r"g_{\omega}(t)"), r"g_\omega(t)")
        for text in (r"g_{\omega}t", r"g_{\omega+1}", r"g_{\omega_1}", r"g_{\operatorname{max}}",
                     r"\sum_{\omega} x", r"g_{\theta", r"\text{g_{\theta}}"):
            self.assertEqual(serialize(text), text)

    def test_auto_size_only_for_flat_tuples(self):
        self.assertEqual(serialize(r"\left( x_2 , y \right) \mapsto z"), r"(x_2 , y) \mapsto z")
        for text in (r"\left( \frac{a}{b}, c \right)", r"\left(x,y\right]",
                     r"\left(x,\right)", r"\left(\left(x,y\right),z\right)", r"\left(x\right)"):
            self.assertEqual(serialize(text), text)


class NaturalTableTests(unittest.TestCase):
    def test_duplicate_row_geometry_is_quarantined(self):
        objects = [(2, (0, 10, 90, 30)), (2, (0, 11, 90, 31)), (2, (0, 33, 90, 54))]
        page = dict(tokens=[dict(start=1, box=[10, 14, 40, 25])])
        rows, withheld = distinct_rows(objects, [0, 0], page)
        self.assertEqual(rows, [(2, (0, 11, 90, 30)), objects[-1]])
        self.assertEqual(withheld, [0])
        page["tokens"].append(dict(start=2, box=[10, 28, 40, 32]))
        self.assertEqual(distinct_rows(objects, [0, 0], page), (objects, []))

    def test_only_distinct_repeated_pair_with_visible_heading(self):
        ink = np.zeros((200, 300), dtype=bool)
        shape = dict(rows=[], cols=[(20, 110), (110, 260)], headers=[0], parents=[], spanning=[])
        for y in range(30, 160, 30):
            shape["rows"].append((y-10, y+10))
            for x in (40, 180):
                ink[y-7:y+7, x:x+36:2] = True
        bounds = (0, 0, 300, 200)
        self.assertFalse(pair_region(ink, bounds))
        for x in (40, 180):
            ink[23:37, x:x+36] = True
        self.assertEqual(pair_region(ink, bounds)[1], 5)
        self.assertIsNone(tracks(ink, shape))
        self.assertTrue(tracks(ink, shape, allow_pair=True))
        ink[83:97, 40:76] = False
        self.assertFalse(pair_region(ink, bounds))
        self.assertIsNone(tracks(ink, shape, allow_pair=True))

    def test_repeated_literal_needs_physical_and_logical_position(self):
        ref = dict(rows=[["Name", "Value"], ["A", "7"], ["B", "7"]], bounds=[0, 0, 100, 90],
                   cuts=[50], centers=[15, 45, 75])
        cell = dict(row=2, column=2, token=dict(text="7", box=[130, 80, 160, 100]), supported=True)
        self.assertEqual(score_positions(None, ref, 2)["missed"], 6)
        trial = dict(positions=[cell, cell, dict(cell, row=3), dict(cell, supported=False)])
        result = score_positions(trial, ref, 2)
        self.assertEqual((result["correct"], result["missed"], len(result["errors"])), (1, 5, 2))
        ref["rows"][1][1] = {"sha256": hashlib.sha256(b"7").hexdigest()}
        self.assertEqual(score_positions(trial, ref, 2), result)
