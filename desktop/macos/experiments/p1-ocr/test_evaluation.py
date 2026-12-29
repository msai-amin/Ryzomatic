import unittest
from unittest.mock import Mock

import numpy as np
from PIL import Image

from audit import fingerprint, judgments
from fallback import additions
from formula_net import Detector, FormulaNet, preprocess
from predict import grid
from score import blockers, compare, evidence, math_hits, table_hits
from reconstruct import complete_relation, reconstruct, review_drafts
from segments import inline_regions, line_boxes, supplement


class EvaluationTests(unittest.TestCase):
    def test_inline_regions_respect_display_and_budget(self):
        def item(x, confidence=.85):
            return dict(kind="inline", box=(x, 5, x+55, 18), confidence=confidence)

        proposals = [item(0), item(90, .55), item(120, .7), item(125, .9), item(140)]
        chosen = inline_regions(proposals, [item(3)], 1000)
        self.assertEqual(chosen, [item(125, .9)])
        self.assertEqual(len(inline_regions([item(x) for x in range(0, 960, 60)], [], 1000)), 5)

    def test_recover_separate_lines_only_on_abstention(self):
        image = Image.new("L", (120, 70), 255)
        image.paste(0, (2, 1, 110, 19))
        image.paste(0, (5, 42, 110, 62))
        box = (0, 0, 120, 70)
        self.assertEqual(len(line_boxes(image, box)), 2)
        base = dict(math=[""], regions=[dict(box=box, kind="display", stop="limit")])
        decoder = Mock()
        decoder.decode.side_effect = [("x = y", "end"), ("z =", "end"),
                                      ("x = y", "end"), ("z = 2", "end")]
        detector = Mock(return_value=[])
        self.assertEqual(supplement(image, base, detector, decoder)[1], [""])
        regions, drafts = supplement(image, base, detector, decoder)
        self.assertEqual(drafts, ["", "x = y", "z = 2"])
        self.assertEqual([r["parent"] for r in regions[1:]], [0, 0])
        self.assertFalse(complete_relation(r"\begin{array}x=1"))
        image.paste(0, (5, 18, 6, 45))
        self.assertFalse(line_boxes(image, box))

    def test_latex_retains_grouping_and_symbols(self):
        self.assertEqual(reconstruct(r"x _ { i } ^ { 2 } = \frac { a } { b } .", "inline"),
                         r"x_i^{2} = \frac{a}{b}")
        self.assertEqual(reconstruct(r"x _ { 12 } ^ { -1 }", "inline"), "x_{12}^{-1}")
        self.assertEqual(reconstruct(r"\alpha b + X = 1.25;", "display"), r"\alpha b + X = 1.25")
        for literal in (r"\text{a, b}", "t...", r"\{A,B\}", r"x\,"):
            self.assertEqual(reconstruct(literal, "display"), literal)
        for invalid in (r"\sqrt{x", r"\input{file}", "}{"):
            self.assertEqual(reconstruct(invalid, "inline"), "")
        self.assertEqual(review_drafts(dict(math=["x=2"], regions=[dict(stop="limit")])), [""])

    def test_cell_review_binds_every_occupied_position(self):
        grid = [[None, {"text": "45450"}]]
        self.assertEqual(list(judgments(grid, [".X"]))[0]["status"], "wrong_text")
        for bad in ([], ["E."], ["."], [".."], [".?"], [".X", ".."]):
            with self.assertRaises(ValueError):
                list(judgments(grid, bad))
        self.assertNotEqual(fingerprint("a", grid), fingerprint("b", grid))
        self.assertNotEqual(fingerprint("a", grid), fingerprint("a", [grid[0][::-1]]))

    def test_previous_display_match_is_a_floor(self):
        report = {"exact": compare(set(), {"b", "c"}), "vs_display": compare({"a"}, {"b", "c"})}
        self.assertTrue(blockers("math-historical", report))

    def test_exact_math_is_case_and_symbol_sensitive_and_consumed_once(self):
        refs = [{"math": s, "id": i} for i, s in enumerate(["x = 5", "x=5", "y=2π"])]
        self.assertEqual(math_hits(refs, ["x=5", "X=5", "y=2n"]), {0})
        self.assertEqual(math_hits(refs, ["x = 50"]), set())

    def test_neighbors_require_all_directions_at_same_location(self):
        a, b, c = [{"text": str(n)} for n in range(3)]
        refs = [{"cell": "1", "left": "0", "down": "2", "id": "r"}]
        self.assertEqual(table_hits(refs, [[[a, b], [a, c]]]), ({"r"}, {"r"}))
        self.assertEqual(table_hits(refs, [[[a, b]], [[b, a], [c]]]), ({"r"}, set()))
        self.assertEqual(table_hits(refs, [[[a, None, b], [None, None, c]]]), ({"r"}, set()))

    def test_original_words_only(self):
        word = dict(text="7", start=2, end=3, box=[11, 11, 14, 14])
        page = {"text": "\U0001d6fc7", "tokens": [word]}
        self.assertEqual(evidence(page, [[[word, None]]], True), 1)
        for bad in [dict(start=1), dict(text="8"), dict(box=[1, 2, 3, 4]), dict(end=4)]:
            with self.assertRaises(ValueError):
                evidence(page, [[[word | bad]]], True)

    def test_offset_and_ambiguous_cells(self):
        objects = [(2, (0, 0, 20, 10)), (1, (0, 0, 10, 10)), (1, (10, 0, 20, 10))]
        word = {"text": "4", "box": [21, 12, 25, 18]}
        self.assertEqual(grid(objects, [word], (10, 10)), [[None, word]])
        self.assertEqual(grid(objects, [word, word], (10, 10)), [[None, None]])
        for extra in [(1, (8, 0, 20, 10)), (5, (0, 0, 20, 10))]:
            self.assertFalse(any(grid(objects+[extra], [word], (10, 10))[0]))

    def test_aggregate_gain_does_not_hide_lost_ids(self):
        report = {"adjacent": compare({"a"}, {"b", "c"}), "targets": compare({"a"}, {"a", "b"})}
        self.assertTrue(blockers("tables-dev", report))
        self.assertTrue(blockers("math-extra", {"exact": compare(set(), set())}))
        self.assertFalse(blockers("math-extra", {"exact": compare({"a"}, {"a", "b"})}))

    def test_fallback_preserves_native_and_rejects_overlaps(self):
        def table(offset):
            return [[{"box": (x+offset, y, x+offset+5, y+5)} for x in (0, 10)] for y in (0, 10)]
        original, extra = table(0), table(30)
        area = (30, 0, 45, 15)
        self.assertEqual(additions([original], [extra], [area]), [extra])
        self.assertEqual(original, table(0))
        self.assertFalse(additions([original], [extra], [(10, 0, 45, 15)]))
        self.assertFalse(additions([], [extra, extra], [area, area]))
        self.assertFalse(additions([], [extra[:1]], [area]))
        self.assertFalse(additions([[[None]]], [extra], [area]))

    def test_detector_removes_letterboxing_and_duplicates(self):
        detector = Detector.__new__(Detector)
        detector.model = Mock()
        proposals = np.array([[384, 384, 100, 30, .01, .9],
                              [384, 384, 100, 30, .02, .8],
                              [384, 40, 10, 10, .05, .9],
                              [290, 390, 10, 10, .1, .2]])
        detector.model.run.return_value = [proposals.T[None]]
        regions = detector(Image.new("RGB", (1536, 768)))
        self.assertEqual(regions, [{"kind": "display", "confidence": .9, "box": (665, 351, 871, 417)}])

    def test_decoder_blank_or_truncated_is_not_a_draft(self):
        decoder = FormulaNet.__new__(FormulaNet)
        crop = Image.new("RGB", (50, 20), "white")
        self.assertEqual(decoder.decode(crop), ("", "blank"))
        crop.putpixel((10, 10), (0, 0, 0))
        self.assertEqual(preprocess(crop).shape, (1, 3, 768, 768))
        decoder.encoder = Mock()
        decoder.encoder.run.return_value = [None]
        decoder.decoder = Mock()
        decoder.decoder.run.return_value = [np.array([7])]
        decoder.cache = []
        self.assertEqual(decoder.decode(crop), ("", "limit"))


if __name__ == "__main__":
    unittest.main()
