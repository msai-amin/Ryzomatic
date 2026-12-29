import unittest
from unittest.mock import Mock, patch

import numpy as np
from PIL import Image

from extend import bands, retry, wide_regions
from scientific import aligned, assemble, consistent, notation
from score import blockers, compare, table_hits
from verify_cells import boundaries, for_index, verify_cell, verify_grid


class ScientificTests(unittest.TestCase):
    def setUp(self):
        self.image = Image.new("L", (200, 160), 255)
        self.box = (0, 0, 200, 160)
        for y in range(5, 160, 32):
            self.image.paste(0, (4, y, 190, y+14))
        self.base = dict(digest="pdf", fingerprint="page", math=[""],
                         regions=[dict(kind="display", box=self.box, stop="limit")])
        self.extra = dict(digest="pdf", fingerprint="page", wide=[], recovered=[])

    def test_five_line_system_keeps_source_order_as_one_draft(self):
        decoder = Mock()
        decoder.decode.side_effect = [(f"C _ {{ {i} }} = x", "end") for i in range(1, 6)]
        item = retry(self.image, self.box, decoder)
        self.extra["recovered"].append(dict(index=0, **item))
        result = assemble(self.base, self.extra)
        self.assertEqual(result["latex"], [r"\begin{aligned}C_1 &= x \\ C_2 &= x \\ C_3 &= x"
                                          r" \\ C_4 &= x \\ C_5 &= x\end{aligned}"])
        self.assertTrue(result["review_only"])
        item["lines"].reverse()
        with self.assertRaises(ValueError):
            assemble(self.base, self.extra)

    def test_continuation_retries_whole_crop_and_never_accepts_prefix(self):
        decoder = Mock()
        decoder.decode.side_effect = [("x=y", "end"), ("+ z", "end"), ("x=y", "limit")]
        item = retry(self.image, self.box, decoder)
        self.assertEqual(decoder.decode.call_args.kwargs, {"max_tokens": 512})
        self.assertEqual(decoder.decode.call_args.args[0].size, self.image.size)
        self.extra["recovered"].append(dict(index=0, **item))
        self.assertEqual(assemble(self.base, self.extra)["latex"], [""])
        self.image.paste(255, (0, 37, 200, 51))
        self.image.paste(0, (4, 44, 190, 45))
        self.assertFalse(bands(self.image, self.box))

    def test_no_alignment_at_nested_conditions_or_incomplete_rows(self):
        for text in [r"f(x=1)", r"\sum_{i=0} a_i", "x=", "b=c+", r"x=1\\y=2"]:
            self.assertFalse(aligned([{"raw": "a=b"}, {"raw": text}]))

    def test_grouped_limits_and_indexed_scripts(self):
        for expression in (r"\int_{0}^{\infty} x^{2}", r"\sum_{i=0}^{N} x_{i}^{2}"):
            for kind in ("display", "inline"):
                self.assertEqual(notation(expression, kind), expression)
        self.assertEqual(notation("x _ { 2 } ^ { 3 } + y_{12}^{-1}", "display"), "x_2^3 + y_{12}^{-1}")
        self.assertEqual(notation(r"\operatorname { s i n }(x)", "display"), r"\operatorname{sin}(x)")

    def test_ragged_arrays_and_unclosed_environments(self):
        self.assertTrue(consistent(r"\begin{array}{c|c}a&b\\c&d\end{array}"))
        for expr in (r"\begin{array}{cc}a&b\\c\end{array}", r"\begin{pmatrix}a\\b&c\end{pmatrix}",
                     r"\begin{aligned}x=1\end{array}", r"\left(x+1", r"a\right)", "x^"):
            self.assertFalse(consistent(expr))

    def test_reject_stale_duplicate_missing_or_overlapping_records(self):
        item = dict(index=0, method="long", raw="a=b", stop="end")
        valid = dict(self.extra, recovered=[item])
        wide = dict(kind="inline", box=self.box, stop="end", raw="a=b")
        for invalid in (self.extra, dict(valid, fingerprint="other"), dict(valid, recovered=[item, item]),
                        dict(valid, wide=[wide])):
            with self.assertRaises(ValueError):
                assemble(self.base, invalid)

    def test_wide_crops_have_an_independent_budget_and_do_not_overlap(self):
        def region(x, confidence=.9):
            return dict(kind="inline", box=(x, 0, x+90, 20), confidence=confidence)
        pool = [region(x) for x in range(0, 800, 100)] + [region(110, .8), region(900, .5)]
        self.assertEqual(wide_regions(pool, [region(0)], 1000), pool[1:5])


class CellTests(unittest.TestCase):
    @patch("verify_cells.read_cell")
    def test_whole_cell_must_agree_with_position_text_and_sign(self, read):
        image = Image.new("L", (60, 40), 255)
        token = dict(box=(5, 5, 30, 25), text="-1.5")
        self.assertEqual(verify_cell(image, token, (26, 0, 60, 40))["reason"], "position")
        read.assert_not_called()
        for words, result in [([("1.5", 99)], "disagreement"), ([("-1.5", 99), ("%", 81)], "disagreement"),
                              ([], "disagreement"), ([("-1.5", 79)], "confidence"), ([("-1.5", 80)], "corroborated")]:
            read.return_value = words
            self.assertEqual(verify_cell(image, token, (0, 0, 60, 40))["reason"], result)

    @patch("verify_cells.read_cell")
    def test_ambiguous_or_empty_columns_block_the_whole_layout(self, read):
        profile = np.zeros(101)
        profile[[0, 48, 52, 100]] = 1
        self.assertEqual(boundaries(profile, 0, 100, 2), [0, 50, 100])
        self.assertIsNone(boundaries(profile, 0, 100, 3))
        image = Image.new("L", (100, 100), 255)
        image.paste(0, (49, 0, 51, 100))
        image.paste(0, (0, 49, 100, 51))
        checks = verify_grid(image, (0, 0, 100, 100), [[None, {"text": "A"}], [None, {"text": "7"}]])
        self.assertEqual(checks[1][1]["reason"], "layout")
        read.assert_not_called()

    def test_index_requires_both_labels_and_preserves_gaps(self):
        grid = [[dict(text=t) for t in row] for row in (["Group", "A", "B", "C"], ["Trial", "1", "2", "3"])]
        checks = [[dict(reason="corroborated", words=[[t["text"], 91]]) for t in row] for row in grid]
        checks[0][2]["reason"] = "disagreement"
        masked = for_index(grid, checks)
        self.assertEqual(masked[1], [grid[1][0], grid[1][1], None, grid[1][3]])
        self.assertFalse(table_hits([dict(id="a", cell="1", right="3")], [masked])[1])
        grid[0][2]["text"] = "A"
        self.assertIsNone(for_index(grid, checks)[1][1])
        checks[1][0]["reason"] = "confidence"
        self.assertFalse(any(any(row) for row in for_index(grid, checks)))
        checks[1][3]["words"][0][0] = "8"
        with self.assertRaises(ValueError):
            for_index(grid, checks)

    def test_filtered_loss_or_disappearing_baseline_blocks_promotion(self):
        gain = compare(set(), {"new"})
        self.assertTrue(blockers("math-historical", dict(exact=gain, vs_prior=gain)))
        lost = compare({"previous"}, {"new", "other"})
        self.assertTrue(blockers("math-extra", dict(exact=gain, vs_prior=lost)))
        hits = compare(set(), set(range(30)))
        self.assertTrue(blockers("tables-dev", dict(adjacent=hits, targets=hits, filtered_pairs=lost)))
