import unittest

import numpy as np

from paired_refine import challenge, neighbors, revise
from physical_marks import labels, read_mark


class ReviewRanking(unittest.TestCase):
    def setUp(self):
        self.peers = [{"prefix":"127"} for _ in range(4)]
        self.scores = np.ones((5,11))
        self.suffixes = ["063"]*4

    def test_different_pairs_no_feedback(self):
        ink = np.arange(52*24,dtype=np.float32).reshape(24,52)
        target = dict(row=4,grid=0,ink=ink)
        bank = [dict(target,row=i,old="12.34") for i in range(10)]
        bank.append(dict(target,row=15,grid=1,old="56.78"))
        rows = [p["row"] for p in neighbors(target,[dict(c,box=[c["row"]]) for c in bank])]
        self.assertEqual(len(rows),len({r//2 for r in rows}))
        self.assertEqual({r//2 for r in rows},{0,1,3,4})
        self.assertTrue(all(abs(r-4)>1 for r in rows))

    def test_no_prefix_copy_without_local_ink(self):
        self.assertEqual(revise("128.060",{},self.peers,self.scores,self.suffixes),"127.060")
        self.scores[2,7] = 0
        self.assertEqual(revise("128.060",{},self.peers,self.scores,self.suffixes),"128.060")

    def test_leave_ambiguous_punctuation_and_multi_digit_changes(self):
        for text in ("127,063","-127.063","+127.063","12063","810.063"):
            self.assertEqual(revise(text,{},self.peers,self.scores,self.suffixes),text)
        self.assertEqual(revise("128.063",{},self.peers[:3],self.scores,self.suffixes),"128.063")

    def test_alternate_fraction_needs_same_cell_support(self):
        votes = ["063","063","068","068"]
        self.assertEqual(revise("127.068",{},self.peers,self.scores,votes),"127.068")
        c = dict(probe="127.063",coarse=dict(text="127.063"))
        self.assertEqual(revise("127.068",c,self.peers,self.scores,votes),"127.063")
        self.assertEqual(revise("127068",c,self.peers,self.scores,votes),"127068")

    def test_no_promotion_from_a_draft(self):
        c = dict(proposal="12.34",supported=False)
        record = dict(vision=[[],[]],words=[[],[]],mark="point")
        self.assertIsNone(challenge(c,record)["approved"])
        self.assertFalse(c["supported"])
        with self.assertRaises(ValueError):
            challenge(c,dict(record,words=[[]]))


class PhysicalMarks(unittest.TestCase):
    def setUp(self):
        self.tile = np.full((60,120),255,np.uint8)
        self.tile[4:44,4:36] = self.tile[4:44,72:110] = 0

    def test_unsupported_and_multiple_marks(self):
        self.assertEqual(read_mark(self.tile),"unknown")
        self.tile[36:44,45:53] = self.tile[36:44,60:68] = 0
        self.assertEqual(read_mark(self.tile),"unknown")

    def test_detached_tail_and_contrast_conflict(self):
        self.tile[36:44,50:58] = 0
        self.assertEqual(read_mark(self.tile),"point")
        self.tile[46:52,50:55] = 0
        self.assertEqual(read_mark(self.tile),"tail")
        self.tile[46:52,50:55] = 130
        self.assertEqual(read_mark(self.tile),"unknown")

    def test_no_truncated_reference_columns(self):
        region = dict(columns=[[1,2],[2,4]],rows=2,marks=[",",".-"])
        self.assertEqual(list(labels([region])),["tail","point","tail","integer"])
        with self.assertRaises(ValueError):
            list(labels([dict(region,marks=["."])]))
        with self.assertRaises(ValueError):
            list(labels([dict(region,marks=[".",",.."])]))
