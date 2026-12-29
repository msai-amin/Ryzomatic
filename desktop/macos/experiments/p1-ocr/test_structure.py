import unittest

import numpy as np
from PIL import Image

from display_structure import decompose, determinants, plan
from independent_cells import agrees, closed_rect
from ruled_headers import local_span, model_spans, spans
from structure_gate import audit_cells
from structure_review import continuation, equals_sign, reconstruct


class DisplayTests(unittest.TestCase):
    def test_determinants_require_all_cells_and_equal_dimensions(self):
        ink = np.zeros((100, 220), dtype=bool)
        for left in (5, 125):
            ink[6:94, [left, left+84]] = True
            for y in (15, 65):
                for x in (left+12, left+53):
                    ink[y:y+21, x:x+17] = True
        method, size, parts = determinants(ink)
        self.assertEqual((method, size, len(parts)), ("determinants", 2, 9))
        self.assertEqual(parts[4][0], "operator")
        ink[65:86, 178:195] = False
        self.assertIsNone(determinants(ink))

    def test_equals_needs_two_undisturbed_horizontal_strokes(self):
        image = Image.new("L", (60, 60), 255)
        for y in (23, 32):
            image.paste(0, (10, y, 50, y+3))
        self.assertTrue(equals_sign(image))
        image.paste(0, (29, 14, 32, 40))
        self.assertFalse(equals_sign(image))

    def test_matrix_partial_decode_abstains(self):
        layout = dict(method="determinants", size=2, parts=[dict(role="entry")]*4)
        readings = [dict(secondary=letter, end="end") for letter in "abcd"]
        self.assertEqual(reconstruct(None, layout, readings), r"\begin{vmatrix}a & b \\ c & d\end{vmatrix}")
        readings[-1]["end"] = "limit"
        self.assertFalse(reconstruct(None, layout, readings))
        with self.assertRaises(ValueError):
            reconstruct(None, layout, readings[:-1])

    def test_continuation_preserves_operators_and_checks_whole_fences(self):
        self.assertEqual(continuation(["x = (a", "+ b)"]), "x = (a + b)")
        self.assertTrue(continuation([r"T:(x,y)\mapsto", r"\left(y,x\right)"]))
        for rows in (["x=1", "y=2"], ["x=[a", "+b)"], ["x=a", "+b]"],
                     ["x=[a", "+"], ["x=a", r"\input{file}"], [r"x\mapsto", "+ b"]):
            self.assertFalse(continuation(rows))

    def test_side_by_side_systems_require_literal_connector(self):
        ink = np.zeros((120, 500), dtype=bool)
        for y in (10, 50, 90):
            ink[y:y+18, 10:180] = True
        for y in (25, 70):
            ink[y:y+22, 285:485] = True
        ink[50:66, 210:255] = True
        method, size, parts = decompose(ink)
        self.assertEqual(method, "systems")
        layout = dict(method=method, size=size, parts=[dict(role=role) for role, _ in parts])
        values = [dict(primary="x=y", stop="end") for _ in parts]
        values[3] = dict(words=[["or", 95]])
        self.assertIn(r"\text{or}", reconstruct(None, layout, values))
        for bad in ([["or", 79]], [["ort", 91]], []):
            values[3] = dict(words=bad)
            self.assertFalse(reconstruct(None, layout, values))

    def test_no_replacing_completed_display_or_parent(self):
        regions = [dict(kind="display", box=[1, 2, 90, 85]), dict(kind="line", box=[1, 2, 90, 30], parent=0)]
        base = dict(regions=regions, extra=dict(wide=[]))
        self.assertFalse(plan(None, base, dict(drafts=[]), ["", "a=b"]))
        self.assertFalse(plan(None, dict(base, regions=regions[:1]), dict(drafts=[]), ["x=y"]))


class HeaderTests(unittest.TestCase):
    def setUp(self):
        self.ink = np.zeros((121, 201), dtype=bool)
        self.ink[[10, 60, 110], 10:191] = True
        self.ink[10:111, [10, 190]] = True
        self.ink[60:111, 100] = True
        self.parent = [9, 11, 189, 61]
        self.children = [[9, 61, 101, 109], [101, 61, 189, 109]]

    def test_merge_requires_a_closed_junction(self):
        self.assertEqual(local_span(self.ink, self.parent, self.children),
                         [[10, 10, 190, 60], [10, 60, 100, 110], [100, 60, 190, 110]])
        self.ink[10:61, 100] = True
        self.assertFalse(local_span(self.ink, self.parent, self.children))
        self.ink[10:110, 100] = False
        self.assertFalse(local_span(self.ink, self.parent, self.children))

    def test_word_crossing_never_erases_a_partial_rule(self):
        self.ink[25:31, 100] = True
        token = {"box": [72, 20, 128, 46]}
        self.assertFalse(local_span(self.ink, self.parent, self.children))
        self.assertTrue(local_span(self.ink, self.parent, self.children, [token]))
        self.ink[24:46, 100] = True
        self.assertFalse(local_span(self.ink, self.parent, self.children, [token]))

    def test_body_span_cannot_be_promoted_to_a_heading(self):
        objects = [(1, (0, 0, 50, 90)), (1, (50, 0, 100, 90)),
                   (2, (0, 0, 100, 30)), (2, (0, 30, 100, 60)), (2, (0, 60, 100, 90)),
                   (5, (0, 0, 100, 30))]
        self.assertFalse(list(model_spans(objects, (0, 0))))
        objects.append((3, (0, 0, 100, 60)))
        [span] = model_spans(objects, (10, 20))
        self.assertEqual(span["children"], [[10, 50, 60, 80], [60, 50, 110, 80]])
        self.assertFalse(spans(self.ink, [10, 100, 190], [10, 60]))

    def test_incomplete_layout_never_proves_position(self):
        layout = (self.ink, [10, 100, 190], [10, 60, 110], 0, 0)
        grid = [[None, None], [None, None]]
        self.assertFalse(closed_rect(layout, grid, 0, 0))
        self.assertEqual(closed_rect(layout, grid, 1, 0), [10, 60, 100, 110])
        self.assertFalse(closed_rect(layout, grid[:1], 0, 0))

    def test_reading_requires_complete_ordered_words(self):
        tokens = [dict(text="North"), dict(text="East")]
        self.assertTrue(agrees(tokens, [["North", 80], ["East", 93]]))
        for words in ([["East", 88], ["North", 93]], [["North", 80]], [["North", 99], ["East", 79]]):
            self.assertFalse(agrees(tokens, words))
        self.assertFalse(agrees([], []))

    def test_position_and_coverage_are_separate_from_literal_text(self):
        grid = [[dict(text="2")]]
        table = dict(original=dict(proposal=grid), masked=[[None]])
        cell = dict(row=0, col=0, literal=[["2", 99]], rect=None, full=None)
        def audit(checks):
            return list(audit_cells({}, table, dict(proposal=grid, cells=checks), ["E"]))
        [outcome] = audit([cell])
        self.assertEqual((outcome["group"], outcome["result"]), ("withheld", "literal_only"))
        for bad in ([], [cell, cell], [dict(cell, col=1)], [dict(cell, full=cell["literal"])]):
            with self.assertRaises(ValueError):
                audit(bad)
