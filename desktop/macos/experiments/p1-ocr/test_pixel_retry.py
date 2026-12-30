import unittest
from unittest.mock import patch

import numpy as np

from mark_rescue import resolve, stable
from dense_confirmation import trace
from pixel_pairs import dot


def read(value):
    return dict(text=value,scores=[.99]*len(value))


class PixelRetry(unittest.TestCase):
    def test_trace_records_veto_before_retry(self):
        tile = np.zeros((20,90),np.uint8)
        paper = dict(sha256="scan",regions=[dict(rows=1,columns=[[0,90]],marks=[","])])
        first = dict(records=[dict(box=[0,0,90,20],followup="tail",
                                   reads=[read("1.238"),read("1,238")])])
        with patch("dense_confirmation.render",return_value=(tile,"raster")), \
                patch("dense_confirmation.tiles",return_value=[([0,0,90,20],tile)]), \
                patch("dense_confirmation.recheck",return_value=("unknown",None)):
            report = trace(paper,first,None)
        self.assertEqual(report["losses"],[0])
        self.assertEqual(report["counts"],{"tail_unknown":1})

    def test_isolated_baseline_mark(self):
        tile = np.full((6,38),255,np.uint8)
        tile[:,3:14] = tile[:,24:34] = 0
        self.assertEqual(dot(tile),"unknown")
        tile[-1,18] = 0
        self.assertEqual(dot(tile),"point")
        tile[-1,21] = 0
        self.assertEqual(dot(tile),"unknown")

    def test_position_consensus(self):
        a,b = ("tail",11,14),("point",16,19)
        self.assertEqual(stable([a]*4+[b,None]),"tail")
        self.assertIsNone(stable([a]*3+[None]))
        self.assertIsNone(stable([a]*5+[b]*4))
        self.assertIsNone(stable([a]*4+[("point",11,14)]*4))

    @patch("mark_rescue.component",return_value=("tail",11,14))
    def test_whole_literal_and_sign(self,_):
        tile = np.zeros((20,90),np.uint8)
        for text,expected in (("1,238","tail"),("1,239","unknown"),("-1,238","unknown")):
            result,_ = resolve(tile,[read("1,238"),read(text)],lambda image:read("1,238"))
            self.assertEqual(result,expected)

    @patch("mark_rescue.component",return_value=("point",11,14))
    def test_new_views_cannot_invent_separator(self,_):
        tile = np.zeros((20,90),np.uint8)
        result,_ = resolve(tile,[read("1,238")]*2,lambda image:read("1.238"))
        self.assertEqual(result,"unknown")
