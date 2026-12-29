import unittest

import numpy as np
from PIL import Image

from holdout_gate import blockers
from natural import wrapped_blockers
from score import compare
from wrapped_cells import bands, corroborate, internal_gap, matched_bands


class BorderlessTest(unittest.TestCase):
    def setUp(self):
        self.shape = dict(rows=[(10, 40), (40, 100), (100, 130), (130, 160)],
                          cols=[(10, 110), (110, 210)], headers=[0], spanning=[], parents=[])
        self.ink = np.zeros((180, 220), dtype=bool)
        for y in [25, 55, 115, 145]:
            self.ink[y-9:y+9, 20:62] = True
            self.ink[y-9:y+9, 130:185] = True
        self.ink[76:94, 130:180] = True

    def test_continuation_stays_in_one_row(self):
        result = bands(self.ink, self.shape)
        self.assertEqual(len(result), 8)
        self.assertEqual([mark[1] for mark, _ in result[1, 1]], [46, 76])

    def test_no_orphan_continuation(self):
        self.ink[46:64, 130:185] = False
        self.assertIsNone(bands(self.ink, self.shape))

    def test_missing_body_entry_or_ambiguous_header(self):
        self.assertIsNone(bands(self.ink, dict(self.shape, spanning=[(0, 0, 1)])))
        self.ink[106:124, 20:62] = False
        self.assertIsNone(bands(self.ink, self.shape))

    def test_no_gutter_crossing(self):
        self.ink[52:60, 55:155] = True
        self.assertIsNone(bands(self.ink, self.shape))

    def test_renderers_must_agree_on_wrap(self):
        first = Image.fromarray(np.where(self.ink, 0, 255).astype("uint8"))
        second = first.copy()
        second.paste(255, (130, 76, 180, 94))
        self.assertIn((1, 1), matched_bands(first, first, self.shape))
        self.assertNotIn((1, 1), matched_bands(first, second, self.shape))

    def test_visible_internal_space(self):
        mark = [20, 16, 62, 34]
        self.ink[16:34, 30:33] = False
        self.assertFalse(internal_gap(self.ink, mark))
        self.ink[16:34, 30:41] = False
        self.assertTrue(internal_gap(self.ink, mark))


class ReadingTest(unittest.TestCase):
    def setUp(self):
        self.groups = [[dict(box=[1, 5, 8, 12], start=0, end=4, text="Line")],
                       [dict(box=[2, 15, 7, 22], start=20, end=23, text="two")]]
        self.readings = [[("Line", 96)], [("two", 92)]]

    def test_keep_each_source_range(self):
        token = corroborate([0, 1], self.groups, self.readings)
        self.assertEqual(token["text"], "Line two")
        self.assertEqual(token["parts"], self.groups)
        self.assertEqual(token["box"], [1, 5, 8, 22])
        self.assertNotIn("start", token)

    def test_require_complete_literal_agreement(self):
        for second in [[], [("two", 79)], [("tw0", 100)]]:
            self.assertIsNone(corroborate([0, 1], self.groups, [self.readings[0], second]))
        self.assertIsNone(corroborate([0, 1], self.groups, self.readings[:1]))

    def test_no_reused_ranges_or_hyphen_guesses(self):
        self.groups[1][0]["start"] = 3
        self.assertIsNone(corroborate([0, 1], self.groups, self.readings))
        self.groups[1][0]["start"] = 20
        self.groups[0][0]["text"] = "Lin-"
        self.readings[0] = [("Lin-", 98)]
        self.assertIsNone(corroborate([0, 1], self.groups, self.readings))

    def test_preserve_prior_location_not_only_count(self):
        prior = dict(row=1, column=1, token={"text": "a"}, supported=True)
        page = dict(pdf="example", refined={"positions": [prior]}, wrapped={"positions": [prior]})
        report = {k: dict(correct=v, total=111, errors=0) for k, v in
                  [("automatic", 0), ("supplied", 7), ("refined", 7), ("wrapped", 111)]}
        report.update(pages=[page], multiline=2)
        self.assertFalse(wrapped_blockers(report))
        report["wrapped"]["correct"] = 110
        self.assertTrue(wrapped_blockers(report))
        report["wrapped"]["correct"] = 111
        page["wrapped"]["positions"] = [dict(prior, row=2)]
        self.assertTrue(wrapped_blockers(report))


class HoldoutTest(unittest.TestCase):
    def test_no_compensation_for_lost_id(self):
        results = {"a": dict(exact=compare({"old"}, {"old"})),
                   "b": dict(exact=compare(set(), set()))}
        self.assertTrue(blockers(results))
        results["b"]["exact"] = compare(set(), {"new", "second"})
        self.assertFalse(blockers(results))
        results["a"]["exact"] = compare({"old"}, set())
        self.assertTrue(blockers(results))


if __name__ == "__main__":
    unittest.main()
