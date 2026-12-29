import unittest

import numpy as np
from PIL import Image

from multiline import reconcile
from open_layout import consensus
from row_context import label_region, measure, row_paths, without_rules
from structure_gate import preserve_structure


class ContinuationTests(unittest.TestCase):
    def test_frozen_displays_and_cells_cannot_be_replaced_by_equal_counts(self):
        display = dict(index=1, method="continuation", box=[1, 2, 3, 4], latex="")
        new = dict(display, method="paired-fences", latex="x = [ a + b ]")
        previous = dict(review_only=True, tables=[dict(row=1)], displays=[display])
        preserve_structure(previous, previous["tables"], [new])
        with self.assertRaises(ValueError):
            preserve_structure(previous, [dict(row=2)], [new])
        with self.assertRaises(ValueError):
            preserve_structure(previous, previous["tables"], [dict(new, box=[2, 2, 4, 4])])
        display["latex"] = "old"
        with self.assertRaises(ValueError):
            preserve_structure(previous, previous["tables"], [new])

    def setUp(self):
        self.layout = dict(method="continuation", parts=[dict(box=[0, 0, 200, 80]), dict(box=[0, 80, 200, 160])])
        self.primary = Image.new("L", (200, 160), 255)
        for box in [(20, 3, 22, 77), (20, 3, 31, 5), (20, 75, 31, 77),
                    (175, 83, 177, 157), (166, 83, 177, 85), (166, 155, 177, 157)]:
            self.primary.paste(0, box)
        self.other = self.primary.resize((400, 320), Image.Resampling.NEAREST)
        self.first = dict(primary=r"x = \Bigg [ a \Bigg ]", stop="end", end="end",
                          secondary=r"\begin{aligned} { x = \Bigg [ a } \\ \end{aligned}")
        self.last = dict(primary="", stop="limit", secondary=r"\qquad + b \Bigg ] ,", end="end")

    def draft(self, first=None, last=None):
        return reconcile(self.layout, [first or self.first, last or self.last], self.primary, self.other)

    def test_only_extra_terminal_fence_can_differ(self):
        self.assertEqual(self.draft(), r"x = \Bigg [ a + b \Bigg ]")
        for change in (dict(stop="limit"), dict(end="limit"), dict(secondary=r"x = \Bigg [ c"),
                       dict(primary=r"x = \Bigg [ a"), dict(primary=r"x = \Bigg [ a + b ]")):
            self.assertFalse(self.draft(first=self.first | change))

    def test_reject_conflicting_completed_or_partial_second_line(self):
        for change in (dict(primary="- b ]", stop="end"), dict(stop="error"), dict(end="limit"),
                       dict(secondary="b ]"), dict(secondary="+ b"), dict(secondary="+ ? ]"),
                       dict(secondary="+ b ] = 1"), dict(secondary="+ ]")):
            self.assertFalse(self.draft(last=self.last | change))

    def test_require_both_rasters_and_both_caps(self):
        self.other.paste(255, (332, 166, 350, 170))
        self.assertFalse(self.draft())
        self.other = self.primary.resize((400, 320), Image.Resampling.NEAREST)
        self.primary.paste(0, (101, 3, 103, 77))
        self.assertFalse(self.draft())


class OpenTableTests(unittest.TestCase):
    def setUp(self):
        self.ink = np.zeros((180, 280), dtype=bool)
        self.shape = dict(rows=[(y-13, y+13) for y in range(30, 160, 30)],
                          cols=[(20, 100), (100, 180), (180, 260)], headers=[0], parents=[], spanning=[])
        for y in range(30, 160, 30):
            for x in (60, 140, 220):
                self.ink[y-7:y+7, x-13:x+13] = True

    def locations(self, **changes):
        return consensus(self.shape | changes, self.ink, self.ink)[0]

    def test_borderless_body_keeps_holes_without_shift(self):
        self.assertEqual(len(self.locations()), 15)
        self.ink[83:97, 124:160] = False
        rects = self.locations()
        self.assertEqual(len(rects), 12)
        self.assertFalse(any(row == 2 for row, _ in rects))
        self.assertEqual(rects[3, 1], [100, 105, 180, 135])
        self.ink[113:127, 124:160] = False
        self.assertFalse(self.locations())

    def test_missing_header_merged_row_or_unregistered_track_abstains(self):
        for changes in (dict(headers=[]), dict(headers=[0, 1]), dict(spanning=[2]),
                        dict(cols=[(20, 160), (155, 180), (180, 260)])):
            self.assertFalse(self.locations(**changes))
        self.ink[70:76, 30:70] = True
        self.assertFalse(self.locations())

    def test_renderers_must_agree(self):
        shifted = np.roll(self.ink, 7, axis=1)
        self.assertFalse(consensus(self.shape, self.ink, shifted)[0])
        self.assertFalse(consensus(self.shape, self.ink, np.roll(self.ink, 7, axis=0))[0])
        self.ink[:, 100] = True
        self.assertFalse(self.locations())

    def test_rule_removal_preserves_original_and_placement(self):
        self.ink[44:46, 20:260] = True
        image = Image.fromarray((~self.ink).astype(np.uint8)*255)
        plain, rules = without_rules(image, self.shape, image.size, 1)
        self.assertTrue(rules)
        self.assertEqual((image.getpixel((50, 44)), plain.getpixel((50, 44))), (0, 255))
        self.assertEqual(len(consensus(self.shape, self.ink, np.asarray(plain) < 165)[0]), 15)

    def test_placement_requires_complete_unique_literal_at_predicted_coordinates(self):
        image = Image.fromarray((~self.ink).astype(np.uint8)*255)
        enlarged = image.resize((560, 360), Image.Resampling.NEAREST)
        grid = [[None]*3 for _ in range(5)]
        def check(word, confidence=95, center=140, extra=False):
            token = dict(text=word, start=0, end=len(word), box=[center-13, 83, center+13, 97])
            grid[2][1] = token
            page = dict(tokens=[token], text=word+" 3")
            if extra:
                page["tokens"].append(dict(text="3", start=len(word)+1, end=len(word)+2, box=[160, 83, 171, 97]))
            saved = dict(positions=[dict(reading=[[word, confidence]])])
            [position] = measure(page, grid, image, enlarged, self.shape, saved)["positions"]
            return position["supported"]
        self.assertTrue(check("-12.4"))
        self.assertFalse(check("12", center=60))
        self.assertFalse(check("12", center=160))
        self.assertFalse(check("12", confidence=79))
        self.assertFalse(check("12", extra=True))
        self.assertFalse(check("12-24"))

    def test_sections_require_repeated_indentation_and_full_children(self):
        self.shape["parents"] = [1]
        self.ink[53:67] = False
        self.ink[53:67, 24:61] = True
        cells, groups, _ = consensus(self.shape, self.ink, self.ink)
        self.assertFalse(cells)
        self.assertEqual(list(groups), [(1, i) for i in range(1, 5)])
        self.ink[83:97, 24:50] = True
        self.assertFalse(consensus(self.shape, self.ink, self.ink)[1])


class RowLabelTests(unittest.TestCase):
    def test_ambiguous_labels_are_local_to_their_parent(self):
        labels = [dict(parent=p, row=i, label=name) for i, (p, name) in enumerate([
            (1, "North"), (1, "Low"), (1, "Low"), (4, "South"), (4, "Low"),
            (6, None), (6, "High")], 1)]
        self.assertEqual(row_paths(labels), [dict(row=5, parent=4, path=["South", "Low"])])
        labels[0]["label"] = "South"
        self.assertFalse(row_paths(labels))

    def test_leader_needs_both_images_and_never_overwrites_source(self):
        image = Image.new("L", (80, 30), 255)
        image.paste(0, (10, 4, 35, 23))
        for x in (39, 45, 51):
            image.paste(0, (x, 21, x+2, 23))
        large = image.resize((160, 60), Image.Resampling.NEAREST)
        token = dict(text="High....", start=9, end=17)
        rect = [0, 0, 80, 30]
        self.assertEqual(label_region(image, large, rect, [token]), (["High"], [[9, 13]], [0, 0, 37, 30]))
        self.assertEqual(token, dict(text="High....", start=9, end=17))
        large.paste(255, (102, 42, 106, 46))
        self.assertEqual(label_region(image, large, rect, [token]), (["High...."], [[9, 17]], rect))
