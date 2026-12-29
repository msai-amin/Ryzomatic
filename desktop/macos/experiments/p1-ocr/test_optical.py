import hashlib
import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import numpy as np
from PIL import Image

from neighbor_bands import check_text, corridor, links, measure, pixels
from neighbor_gate import matches
from raster_review import apostrophe, final_marks, line_text
from stage_rasters import independent


class OpticalEvidence(unittest.TestCase):
    def test_apostrophe_is_not_a_prime(self):
        self.assertTrue(apostrophe("isn't", ["isn\u2019t"]*2))
        self.assertFalse(apostrophe("3'4", ["3\u20194"]*2))
        self.assertFalse(apostrophe("x'", ["x\u2019"]*2))
        self.assertFalse(apostrophe("isn't", ["isn\u2019t", "isn't"]))

    def test_both_stems_and_final_period_required(self):
        page = np.full((30, 40), 255, dtype=np.uint8)
        page[:, :12] = page[:9, 18:22] = page[:9, 25:29] = page[26:, 36:] = 0
        self.assertTrue(final_marks(Image.fromarray(page), (0, 0, 40, 30)))
        page[26:, 36:] = 255
        self.assertFalse(final_marks(Image.fromarray(page), (0, 0, 40, 30)))

    def test_weak_or_conflicting_text(self):
        self.assertIsNone(line_text([dict(text="0", confidence=.79)]))
        vote = [("1", 91)]
        self.assertTrue(check_text("1", "1", [vote]))
        self.assertFalse(check_text("1", None, [vote]))
        self.assertTrue(check_text("1", None, [vote, vote]))
        self.assertFalse(check_text("1", "1", [vote, [("7", 90)]]))
        self.assertFalse(check_text("1", "7", [vote, vote]))

    def test_source_binding(self):
        with TemporaryDirectory() as tmp, patch("stage_rasters.ROOT", Path(tmp)):
            dest = Path(tmp)/"raster-only"/"page.pdf.png"
            dest.parent.mkdir()
            Image.new("L", (4, 4), 255).save(dest)
            stamp = dict(fingerprint="page", raster=hashlib.sha256(dest.read_bytes()).hexdigest())
            dest.with_suffix(".stamp").write_text(json.dumps(stamp))
            self.assertEqual(independent(Path("page.pdf.json"), "page").size, (4, 4))
            with self.assertRaises(ValueError):
                independent(Path("page.pdf.json"), "other")
            Image.new("L", (4, 4), 0).save(dest)
            with self.assertRaises(ValueError):
                independent(Path("page.pdf.json"), "page")


class NeighborEvidence(unittest.TestCase):
    def setUp(self):
        self.layers = tuple(np.zeros((100, 100), dtype=np.uint8) for _ in range(3))
        self.left = [6, 10, 16, 26]
        self.right = [54, 10, 64, 26]

    def test_single_separator_and_missing_cell(self):
        ink, _, vertical = self.layers
        vertical[:, 23] = 1
        self.assertTrue(corridor(self.layers, self.left, self.right, True))
        vertical[:, 44] = 1
        self.assertFalse(corridor(self.layers, self.left, self.right, True))
        vertical[:, 44] = 0
        ink[14:21, 34] = 1
        self.assertFalse(corridor(self.layers, self.left, self.right, True))

    def test_blank_or_rule_is_not_a_glyph(self):
        page = np.full((100, 100), 255, dtype=np.uint8)
        page[:, 10] = 0
        self.assertIsNone(measure(pixels(page), self.left))

    def test_both_views_and_reciprocity_required(self):
        def proposal(pos, anchor, supported=True):
            return dict(mark=pos, other=pos, token=dict(start=anchor), supported=supported)

        pair = [proposal(self.left, 1), proposal(self.right, 5)]
        self.assertEqual(links(pair, self.layers, self.layers), [[0, "right", 1]])
        other = tuple(a.copy() for a in self.layers)
        other[0][15:20, 23] = 1
        self.assertFalse(links(pair, self.layers, other))
        near = proposal([25, 11, 35, 25], 3, False)
        self.assertFalse(links(pair+[near], self.layers, self.layers))
        self.assertFalse(links([pair[0], proposal(self.right, 1)], self.layers, self.layers))

    def test_direction_and_multi_neighbor_requirements(self):
        ref = dict(cell="B", up="A")
        self.assertTrue(matches(ref, "A", "down", "B"))
        self.assertFalse(matches(ref, "B", "down", "A"))
        self.assertFalse(matches(ref, "A", "right", "B"))
        with self.assertRaises(ValueError):
            matches(dict(ref, right="C"), "A", "down", "B")
