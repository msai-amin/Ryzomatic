import unittest

import numpy as np

from archive_pairs import reconcile
from ink_fit import alternatives, select
from primary_challenge import competing
from tail_witness import corroborated, dense, optical_mark
from third_reader import decode, validate_read


def reading(text,score=.99):
    return dict(text=text,scores=[score]*len(text))


class WholeReading(unittest.TestCase):
    def test_repeat_blank_and_unrestricted_symbols(self):
        labels = ["","1","-",",","x"]
        stream = [0,2,2,1,1,0,1,3,4]
        self.assertEqual(decode(np.eye(5)[stream],labels),reading("-11,x",1.))
        self.assertEqual(decode(np.eye(5)[[0]],labels),reading(""))

    def test_reject_malformed_probabilities(self):
        for scores in (np.array([[.5,np.nan]]),np.ones((1,2)),np.eye(3)):
            with self.assertRaises(ValueError):
                decode(scores,["","a"])

    def test_replay_rejects_bad_or_missing_scores(self):
        for r in (reading("123",np.nan),reading("1",1.1),dict(text="123",scores=[.9])):
            with self.assertRaises(ValueError):
                validate_read(r)

    def test_archive_needs_two_exact_views_and_prior_evidence(self):
        v = "1234.056"
        prior = dict(corroborated=True,shape=v,conflict=False)
        self.assertEqual(reconcile([reading(v),reading(v,.5)],False,prior,None),v)
        self.assertIsNone(reconcile([reading(v),reading("1234,056")],False,prior,None))
        self.assertIsNone(reconcile([reading(v,.6)]*2,False,prior,None))
        prior["conflict"] = True
        self.assertIsNone(reconcile([reading(v)]*2,False,prior,None))
        self.assertEqual(reconcile([reading(v)]*2,False,prior,v),v)

    def test_dash_needs_empty_digit_evidence(self):
        self.assertEqual(reconcile([reading("---")]*2,True,None,None),"-")
        self.assertIsNone(reconcile([reading("---"),reading("1")],True,None,None))
        with self.assertRaises(ValueError):
            reconcile([],True,None,None)


class PunctuationWitness(unittest.TestCase):
    def setUp(self):
        self.tile = np.full((60,120),255,np.uint8)
        self.tile[4:44,4:36] = self.tile[4:44,72:110] = 0
        self.tile[36:44,50:58] = 0
        self.tile[44:53,50:55] = 130
        self.reads = [reading("11, 223"),reading("11,223")]

    def test_requires_aligned_tail_despite_dark_point(self):
        self.assertTrue(corroborated(self.tile,self.reads))
        self.tile[44:53,50:55] = 255
        self.assertFalse(corroborated(self.tile,self.reads))
        self.assertEqual(dense(self.tile,self.reads),"unknown")

    def test_confidence_is_for_the_actual_mark_only(self):
        self.reads[0]["scores"][2] = .94
        self.assertIsNone(optical_mark(self.reads))
        self.reads[0]["scores"][2] = 1.
        self.reads[0]["scores"][3] = .5
        self.assertEqual(optical_mark(self.reads),"tail")

    def test_incompatible_whole_strings_abstain(self):
        for text in ("11.223","-11,223","11,22","11, 2 23","11,2,23",""):
            self.assertIsNone(optical_mark([self.reads[0],reading(text)]))
        with self.assertRaises(ValueError):
            optical_mark(self.reads[:1])


class CompetingDraft(unittest.TestCase):
    def test_no_digit_splicing(self):
        e = dict(mark="point",vision=["214.012",None])
        short = [reading("012")]*2
        self.assertEqual(competing("213,812","213.012",short,e),"213.012")
        for old,new in (("-213,812","213.012"),("213.812","214.012"),("213,812","213,012")):
            self.assertIsNone(competing(old,new,short,e))
        self.assertIsNone(competing("213,812","213.012",short,dict(e,mark="unknown")))
        self.assertIsNone(competing("213,812","213.012",[reading("012",.5)]*2,e))

    def test_single_position_candidates_include_leading_zero(self):
        values = alternatives("012")
        self.assertEqual(len(set(values)),28)
        self.assertIn("002",values)
        self.assertNotIn("000",values)
        with self.assertRaises(ValueError):
            alternatives("12")

    def test_fit_requires_repeatable_support_for_a_disputed_position(self):
        groups = ["012","052","062","012"]
        a = dict(seed=1,pooled="022",closest="022",ratio=6.)
        b = dict(a,seed=2)
        self.assertEqual(select("012",groups,[a,b]),"022")
        self.assertIsNone(select("012",["012"]*4,[a,b]))
        for bad in (a,dict(b,pooled="062"),dict(b,closest="012"),dict(b,ratio=1.),
                    dict(b,ratio=np.nan),dict(b,ratio=np.inf)):
            self.assertIsNone(select("012",groups,[a,bad]))
