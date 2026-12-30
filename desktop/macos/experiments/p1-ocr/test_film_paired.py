import unittest

from film_paired import review, verify
from native_cells import optical


class PairedFilmTests(unittest.TestCase):
    def setUp(self):
        self.v = "1234.567"
        self.both = [self.v]*2
        self.empty = [""]*4
        self.good = self.both+["",""]
        self.old = dict(row=0,column=0,verified=self.v,prior=self.v,
                        conflict=False,previous_conflict=False)

    def test_one_complete_reader(self):
        self.assertEqual(verify(self.both,[self.empty,self.good]),self.v)
        self.assertIsNone(verify([self.v,""],[self.good,self.good]))
        self.assertIsNone(verify(self.both,[[self.v,"",self.v,self.v],["",self.v,"",""]]))
        with self.assertRaises(ValueError):
            verify(self.both,[self.good])

    def test_conflict_veto(self):
        for rival in ("1234,567","1234.587","-1234.567"):
            groups = [self.good,["","","",rival]]
            self.assertIsNone(verify(self.both,groups))
            row, = review([groups],[self.both],[self.old])
            self.assertIsNone(row["combined"])

    def test_abstention_does_not_promote(self):
        groups = [self.empty,self.empty]
        for previous in (None,self.v):
            row, = review([groups],[self.both],[dict(self.old,verified=previous)])
            self.assertIsNone(row["fixed"])
            self.assertEqual(row["combined"],previous)

    def test_confidence_per_word(self):
        self.assertIsNone(optical([("1234.",99),("567",79.99)]))
        self.assertEqual(optical([(self.v,80)]),self.v)

    def test_leader_is_not_a_missing_number(self):
        leader = dict(self.old,verified="-",prior="-")
        with self.assertRaises(ValueError):
            review([[self.empty,self.good]],[self.both],[leader])
