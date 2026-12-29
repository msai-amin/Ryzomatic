import unittest
from collections import Counter
from unittest.mock import Mock, patch

import numpy as np
from PIL import Image

from checkpoint import blockers, check_grid
from context_cells import axes, axis_parts, contextual_mask
from math_review import compact, reconstruct_page
from score import compare
from specialist import MathRecognizer, candidates


class SpecialistTests(unittest.TestCase):
    def setUp(self):
        region = dict(kind="display", box=[0, 0, 60, 25])
        self.base = dict(review_only=True, regions=[region], latex=[r"f_{x}=0"], extra={"wide": []})
        self.extra = dict(box=[70, 0, 130, 20], kind="inline", confidence=.8)
        self.run = dict(size=[150, 100], review_only=True, proposals=[self.extra],
                        drafts=[dict(self.extra, stop="end", raw="a _ { i } = x")])

    def test_existing_draft_is_never_reformatted_or_overwritten(self):
        self.assertEqual(reconstruct_page(self.base, self.run), [r"f_{x}=0", "a_i = x"])
        self.run["drafts"][0]["index"] = self.run["proposals"][0]["index"] = 0
        with self.assertRaises(ValueError):
            reconstruct_page(self.base, self.run)

    def test_reject_missing_changed_or_truncated_predictions(self):
        row = self.run["drafts"][0]
        for drafts in ([], [dict(row, box=[75, 0, 130, 20])], [row, row], [dict(row, stop="limit")]):
            with self.assertRaises(ValueError):
                reconstruct_page(self.base, dict(self.run, drafts=drafts))
        for bad in ("x ^ {", r"\input{file}", "x=?", r"\begin{array}{cc}a&b\\c\end{array}"):
            self.assertEqual(reconstruct_page(self.base, dict(self.run, drafts=[dict(row, raw=bad)]))[1], "")

    def test_no_parent_retries_or_overlapping_regions(self):
        self.base["latex"][0] = ""
        self.assertEqual(candidates(self.base, [], 150)[0]["index"], 0)
        self.base["regions"].append(dict(box=[0, 0, 60, 12], parent=0, kind="line"))
        self.base["latex"].append("a=b")
        pool = [self.extra, dict(self.extra, box=[50, 0, 145, 20]), self.extra]
        self.assertEqual(candidates(self.base, pool, 150), [self.extra])

    def test_specialist_only_cleanup_preserves_scope(self):
        self.assertEqual(compact(r"\begin{array}{r}{x_{i}=1}\end{array}"), "x_i=1")
        for raw in (r"x_{ij}", r"\int_{a}^{b} y_{i}", r"\begin{array}{cc}a&b\end{array}"):
            self.assertEqual(compact(raw), raw)

    def test_model_abstains_on_special_tokens_and_unfinished_sequences(self):
        model = MathRecognizer.__new__(MathRecognizer)
        model.encoder, model.decoder, model.tokenizer = Mock(), Mock(), Mock()
        model.encoder.run.return_value = [None]
        crop = Image.new("L", (20, 20), 255)
        self.assertEqual(model.decode(crop), ("", "blank"))
        crop.putpixel((5, 5), 0)
        logits = np.eye(6, dtype=np.float32)
        for token, status in [(3, "unknown"), (5, "limit")]:
            model.decoder.run.return_value = [logits[token][None, None]]
            self.assertEqual(model.decode(crop, max_tokens=2), ("", status))
        model.tokenizer.decode.assert_not_called()


class ContextTests(unittest.TestCase):
    def setUp(self):
        self.image = Image.new("L", (200, 100), 255)
        self.words = [dict(text="Alpha", start=0, end=5, box=[120, 3, 180, 19]),
                      dict(text="Group", start=14, end=19, box=[125, 25, 180, 43])]
        self.page = dict(tokens=self.words, text="Alpha ignored Group")
        self.label = dict(row=0, col=1, agreed=True, parts=self.words)
        self.name, self.number = {"text": "Sample"}, {"text": "2.3"}
        self.record = dict(proposal=[[None, None], [self.name, self.number]],
                           checks=[[None, None], [dict(reason="corroborated", words=[[w, 95]])
                                                 for w in ("Sample", "2.3")]],
                           masked=[[None, None], [None, None]])

    @patch("context_cells.ruled_layout", return_value=([0, 100, 200], [0, 50, 100]))
    @patch("context_cells.read_cell")
    def test_complete_ordered_second_read_is_required(self, read, layout):
        for result, valid in [([("Alpha", 92), ("Group", 80)], True), ([("Alpha", 92)], False),
                              ([("Alpha", 92), ("Group", 79)], False),
                              ([("Group", 98), ("Alpha", 95)], False)]:
            read.return_value = result
            labels = axes(self.page, self.image, (0, 0, 200, 100), self.record["proposal"])
            self.assertEqual(labels[0]["agreed"], valid)
            self.assertEqual(bool(contextual_mask(self.record, labels)[1][1]), valid)
        layout.return_value = None
        self.assertFalse(axes(self.page, self.image, (0, 0, 200, 100), self.record["proposal"]))

    def test_distinct_spans_no_synthetic_range_or_hidden_neighbor(self):
        masked = contextual_mask(self.record, [self.label])
        self.assertEqual(masked[0][1], dict(text="Alpha Group", parts=self.words))
        self.assertIs(masked[1][1], self.number)
        self.assertIsNone(masked[0][0])
        self.record["checks"][1][1]["reason"] = "disagreement"
        self.assertFalse(any(any(row) for row in contextual_mask(self.record, [self.label])))
        self.record["checks"][1][1] = dict(reason="corroborated", words=[["-2.3", 99]])
        with self.assertRaises(ValueError):
            contextual_mask(self.record, [self.label])

    def test_reject_stale_range_same_line_and_straddling_word(self):
        rect = (100, 0, 200, 50)
        self.assertEqual(axis_parts(self.page, rect), self.words)
        self.words[1]["start"] = 13
        with self.assertRaises(ValueError):
            axis_parts(self.page, rect)
        for invalid in ([120, 4, 180, 20], [75, 25, 160, 43]):
            self.words[1]["box"] = invalid
            self.assertFalse(axis_parts(self.page, rect))

    def test_no_insertions_in_body_or_over_existing_labels(self):
        for r, c in [(0, 0), (1, 0), (1, 1)]:
            with self.assertRaises(ValueError):
                contextual_mask(self.record, [dict(self.label, row=r, col=c)])

    def test_duplicate_header_cannot_authorize_values(self):
        self.record["proposal"][0].append(None)
        self.record["proposal"][1].append({"text": "9"})
        self.record["checks"][0].append(None)
        self.record["checks"][1].append(dict(reason="corroborated", words=[["9", 97]]))
        for row in self.record["masked"]:
            row.append(None)
        labels = [self.label, dict(self.label, col=2, agreed=False)]
        self.assertFalse(any(any(row) for row in contextual_mask(self.record, labels)))

    def test_review_rejects_missing_label_judgment_or_wrong_position(self):
        table = dict(original=self.record, masked=contextual_mask(self.record, [self.label]))
        for code, axes in [("EE", {}), ("EP", {"1,2": "Alpha Group"})]:
            with self.assertRaises(ValueError):
                check_grid(table, dict(rows=["..", code], axes=axes), Counter())

    def test_net_gain_cannot_hide_a_loss(self):
        lost = compare({"a"}, {"b", "c"})
        self.assertTrue(blockers({"math-historical": dict(exact=lost)}))
        metrics = dict(previous=lost, native=compare(set(), {"new"}))
        self.assertTrue(blockers({"tables-dev": dict(targets=metrics, adjacent=metrics, audit={})}))
        self.assertTrue(blockers({"math-next": dict(exact=compare({"a"}, {"a"}))}))
