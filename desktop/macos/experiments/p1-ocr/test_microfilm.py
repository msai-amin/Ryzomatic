import json
import unittest

import numpy as np

from microfilm import consensus, leader, repair, shape


class FilmTests(unittest.TestCase):
    def test_cross_read_needs_all_views_and_one_difference(self):
        r = dict(value="1234.567",intact=True,conflict=False,reads=["1234.567"]*6)
        self.assertEqual(repair("1234560",r),"1234567")
        self.assertEqual(repair("1234500",r),"1234500")
        for change in (dict(conflict=True),dict(intact=False),dict(reads=r["reads"][:5]+[""])):
            self.assertEqual(repair("1234560",dict(r,**change)),"1234560")

    def test_same_engine_is_one_vote(self):
        self.assertEqual(consensus(["1234.567"]*2+[""]*4),(None,False))
        with self.assertRaises(ValueError):
            consensus(["1234.567"]*5)

    def test_conflict_stays_visible(self):
        self.assertEqual(consensus(["1234.567"]*4+["1234.557"]*2),("1234.567",True))
        self.assertEqual(consensus(["1234.567","1234.557"]+["1234.567"]*4),(None,True))

    def test_no_synthesized_point(self):
        self.assertEqual(consensus(["1234,567"]*6),(None,False))
        self.assertEqual(consensus(["1234,567"]*4+["1234.567"]*2),("1234.567",False))
        self.assertEqual(consensus(["-1234.567"]*6),(None,False))

    def test_leader_is_not_empty(self):
        tile = np.full((28,156),255,np.uint8)
        self.assertFalse(leader(tile))
        tile[18:21,5:150:13] = 40
        self.assertEqual(json.dumps(leader(tile)),"true")
        tile[1:18,5] = 40
        self.assertFalse(leader(tile))

    def test_descent_requires_stability(self):
        self.assertEqual(shape([[1,5]]*3),"tail")
        self.assertEqual(shape([[0,4]]*3),"point")
        self.assertEqual(shape([[1,5],[0,4],[1,5]]),"unknown")
        self.assertEqual(shape(None),"unknown")
