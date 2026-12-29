import unittest

from predict import grid
from score import blockers, compare, evidence, math_hits, table_hits


class EvaluationTests(unittest.TestCase):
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


if __name__ == "__main__":
    unittest.main()
