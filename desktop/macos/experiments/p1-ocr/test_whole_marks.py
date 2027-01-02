import unittest

import numpy as np

from pixel_pairs import distance_view
from reciprocal_review import consistent, suggest
from whole_marks import decide


def reads(*values):
    return [dict(text=v,scores=[.99]*len(v)) for v in values]


class WholeMarks(unittest.TestCase):
    def test_whole_agreement_including_digits(self):
        texts = ["1, 230","1,230"]*2
        self.assertEqual(decide(texts,reads("1.230","1,230")),"tail")
        for v in ("1.230","1,231","1 230","-1,230",None):
            self.assertEqual(decide(texts[:3]+[v],reads("1.230","1,230")),"unknown")
        for v in ("1.231","-1,230","1230"):
            self.assertEqual(decide(texts,reads(v,"1,230")),"unknown")

    def test_integer_is_not_a_mark(self):
        self.assertEqual(decide(["1000"]*4,reads("1000","1000")),"unknown")
        with self.assertRaises(ValueError):
            decide(["1.230"]*3,reads("1.230","1.230"))

    def test_reciprocal_rounding(self):
        self.assertTrue(consistent("2.500","4,000"))
        self.assertTrue(consistent("2.500","4,001"))
        self.assertFalse(consistent("2.500","4,002"))
        self.assertFalse(consistent("2.500","4.000"))
        self.assertFalse(consistent("2.50","4,000"))

    def test_context_never_invents_literal(self):
        a = dict(box=[0,0,40,20],reads=reads("2.500","2. 500"))
        b = dict(box=[60,0,100,20],reads=reads("4,000","4.000"))
        words = [[("4,",89),("000",92)]]
        self.assertEqual(suggest(a,b,words),"4,000")
        self.assertIsNone(suggest(a,b,[[("4,000",79)]]))
        self.assertIsNone(suggest(a,dict(b,reads=reads("4.000","4.000")),words))
        self.assertIsNone(suggest(a,dict(b,reads=reads("4,000","4,001")),words))
        with self.assertRaises(ValueError):
            suggest(a,dict(b,box=[60,1,100,21]),words)

    def test_distance_preserves_sample_centers(self):
        tile = np.full((6,38),255,np.uint8)
        tile[1:5,5:7] = tile[-1,19] = 0
        view = distance_view(tile)
        np.testing.assert_array_equal(view[12:-8:8,12:-8:8]<128,tile==0)
