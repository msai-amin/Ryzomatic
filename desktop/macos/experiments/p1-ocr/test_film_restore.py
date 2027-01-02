import unittest

import numpy as np

from film_restore import compare, confirm, restore, views
from unittest.mock import patch
from film_separator import joint


class FilmRestoreTests(unittest.TestCase):
    @patch("film_restore.line_text",side_effect=lambda s:s)
    def test_retry_does_not_authorize_fixed_pass(self,unused):
        v = "1234.567"
        prior = dict(row=0,column=0,value=v,intact=False,conflict=True,reads=[v]*6)
        record = dict(vision=[v,v],words=[[(v,c)] for c in (79,95,95,95)])
        result, = compare([record],[prior])
        self.assertEqual(result["retry"],v)
        self.assertIsNone(result["verified"])
        record["words"][-1] = [("1234.557",99)]
        self.assertIsNone(compare([record],[prior])[0]["retry"])

    def test_intact_pair_of_views_per_reader(self):
        v = "1234.567"
        self.assertEqual(confirm([v,v],["",v,v,""]),v)
        self.assertIsNone(confirm([v,v],["",v,"",""]))
        self.assertIsNone(confirm([v,""],[v]*4))
        with self.assertRaises(ValueError):
            confirm([v,v],[v,v])

    def test_conflicting_read_vetoes(self):
        v = "1234.567"
        for rival in ("1234.587","1234,567","-1234.567"):
            self.assertIsNone(confirm([v,v],[v,v,v,rival]))
            self.assertIsNone(confirm([rival,v],[v]*4))
            self.assertIsNone(confirm([v,v],[v]*2+[rival]*2))

    def test_no_punctuation_inference(self):
        for s in ("1234567","1234,567","-1234.567",""):
            self.assertIsNone(confirm([s,s],[s]*4))

    def test_flat_paper(self):
        base = np.full((28,156),255,np.uint8)
        self.assertTrue(np.array_equal(restore(base,18),base))
        self.assertEqual(len(list(views(base))),4)

    def test_literal_requires_both_scans(self):
        self.assertEqual(joint("point","point"),"point")
        self.assertEqual(joint("tail","point"),"unknown")
        self.assertEqual(joint("unknown","tail"),"unknown")
        self.assertEqual(joint("comma","comma"),"unknown")
