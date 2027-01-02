import unittest

from baseline_marks import classify
from fusion import revise, reconcile
from scan_repeat import check


class DraftTests(unittest.TestCase):
    def test_distinct_pairs(self):
        peers = [dict(row=r,prefix="1234") for r in (0,1,2,4)]
        args = ("1235000","1235000","1234.000",[])
        self.assertEqual(revise(*args,peers),"1235000")
        peers.append(dict(row=6,prefix="1234"))
        self.assertEqual(revise(*args,peers),"1234000")

    def test_suffix(self):
        args = ("1234000","1234010","1234.010")
        group = [("1234","010")]
        self.assertEqual(revise(*args,group,[]),"1234000")
        self.assertEqual(revise(*args,group*2,[]),"1234010")

    def test_no_splicing(self):
        for other in ("1234,010","1235.010","1234.011","1234.O10",None):
            self.assertEqual(reconcile("1234000","1234010","1234.000",other,[]),"1234000")

    def test_descent(self):
        self.assertEqual(classify([0,.01,.02]),"point")
        self.assertEqual(classify([.18,.17,.19]),"tail")
        for values in ([0,None,0],[0,.07,.12],[.19,.18,0],[]):
            self.assertEqual(classify(values),"unknown")

    def test_external_completeness(self):
        lines = [f"{stage} {page} 10" for page in
                 ("nbsreport4274","mp240p9","nbsspecialpublication305supp1")
                 for stage in ("TRACE","REOPEN","EXTERNAL")]
        self.assertEqual(len(check("\n".join(lines),True)[0]),3)
        for invalid in (lines[:-1],lines+lines,lines[:1]+lines[2:]):
            with self.assertRaises(ValueError):
                check("\n".join(invalid),True)
