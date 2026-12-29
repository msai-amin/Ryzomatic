import unittest
from unittest.mock import patch

from PIL import Image

from native_cells import display, native_words, spaced_ratio, verify_line


class NativeCells(unittest.TestCase):
    def setUp(self):
        self.line = ([3, 1, 27, 11], [0, 0, 30, 12])
        self.image = Image.new("L", (30, 12), 255)
        self.page = {"text": "word", "tokens": [
            dict(text="word", start=0, end=4, box=[3, 1, 27, 11])]}

    def test_ratio_requires_clear_separation(self):
        for x in (3, 10, 22):
            self.image.paste(0, (x, 1, x+5, 11))
        self.assertEqual(spaced_ratio("1:4", self.image, self.line[0]), "1: 4")
        self.assertIsNone(spaced_ratio("124", self.image, self.line[0]))
        self.image.paste(0, (13, 2, 23, 9))
        self.assertIsNone(spaced_ratio("1:4", self.image, self.line[0]))

    def test_no_interpolation_or_dropped_glyph(self):
        self.assertEqual(native_words(self.page, self.line), self.page["tokens"])
        self.page["tokens"][0]["box"][0] = 10
        self.assertFalse(native_words(self.page, self.line))

    def test_untraceable_span(self):
        self.page["text"] = "ward"
        with self.assertRaises(ValueError):
            native_words(self.page, self.line)

    @patch("native_cells.dictionary", return_value={"example", "well", "known", "wellknown"})
    def test_wrap_does_not_join_hyphenated_compounds(self, _):
        self.assertEqual(display(["An exam-", "ple here"]), "An example here")
        self.assertIsNone(display(["well-", "known"]))
        self.assertIsNone(display(["mis-", "read"]))

    @patch("native_cells.read", return_value=[("w0rd", 99)])
    @patch("native_cells.read_cell", return_value=[("word", 99)])
    def test_conflicting_renders_need_independent_vision_support(self, *_):
        self.assertIsNone(verify_line(self.page, {"text": "", "tokens": []}, self.image, self.image, self.line))
        result = verify_line(self.page, self.page, self.image, self.image, self.line)
        self.assertEqual(result["text"], "word")
        self.assertTrue(result["vision"])

    @patch("native_cells.read", return_value=[("w0rd", 99)])
    @patch("native_cells.read_cell", return_value=[("w0rd", 99)])
    def test_never_select_native_alone(self, *_):
        self.assertIsNone(verify_line(self.page, self.page, self.image, self.image, self.line))
