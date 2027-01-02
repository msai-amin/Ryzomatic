import unittest

import numpy as np

from ink_trials import eligible, views
from scan_repeat import check


class InkTrialTests(unittest.TestCase):
    def test_independent_support_needed_per_engine(self):
        text = "1234.567"
        c = dict(probe=text,figure_agreement=text)
        self.assertTrue(eligible(dict(c,whole_readings=[text,None]*4)))
        for readings in ([text]*7,[text]*4+[None]*4,[text]*7+["1234,567"]):
            self.assertFalse(eligible(dict(c,whole_readings=readings)))

    def test_full_extent_and_distinct_profiles(self):
        tile = np.full((6,38),255,np.uint8)
        tile[:,3:6] = tile[-1,20] = 0
        images = list(views(tile))
        self.assertEqual(len({v.tobytes() for v in images}),3)
        self.assertTrue(all(v.shape==(80,400) for v in images))

    def test_incomplete_trace_rejected(self):
        with self.assertRaises(ValueError):
            check("METRIC scans 10 errors 22 of 1483")
