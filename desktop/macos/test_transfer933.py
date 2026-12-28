import sys
from pathlib import Path
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parent))
import transfer933 as transfer
import anchor933


class Transfer(unittest.TestCase):
    def test_extent(self):
        q = "How much is wheat distributed over the valley?"
        t = "Wheat is distributed over large areas in the valley."
        a = dict(span="large areas",margin=3)
        self.assertEqual(anchor933.anchor(q,t,a,a,"over large areas")[0],t)
        self.assertIsNone(anchor933.anchor(q,t,a,a,"small areas"))
        self.assertIsNone(anchor933.anchor(q,t,a,dict(a,margin=-1),"over large areas"))
        self.assertIsNone(anchor933.anchor(q,t.replace("valley","mountains"),a,a,"over large areas"))
        self.assertIsNone(anchor933.anchor(q,t.replace("is","is not",1),a,a,"over large areas"))

    def test_repeated_event(self):
        q = "Which tower was rebuilt in 1970?"
        t = "Tower Red opened in 1800. Tower Red fell but a reconstruction of the tower was established in St. Paul in 1970."
        a = dict(span="Tower Red",margin=4)
        self.assertEqual(anchor933.anchor(q,t,a,a,"Tower Red")[0],t.split(". ",1)[1])
        self.assertIsNone(anchor933.anchor(q,t+" Tower Red was moved in 1970.",a,a,"Tower Red"))
        self.assertIsNone(anchor933.anchor(q,t.replace("1970","1980"),a,a,"Tower Red"))

    def test_frozen_profile(self):
        profile = transfer.load(transfer.FROZEN)
        rows = [dict(p=p,x=[0]*10) for p in (.3,.8999,.9,.98)]
        results = transfer.calibrate(profile,rows,domain="narrative")
        self.assertEqual([p>=.9 for p in results],[False,False,True,True])
        self.assertEqual(transfer.calibrate(profile,rows,domain="unknown"),[r["p"] for r in rows])

    def setUp(self):
        self.profile = dict(domain="narrative",edition="pro",mode="reader-only",
                            train=transfer.HASHES["train"],
                            model=dict(direct=dict(center=[0]*11,scale=[1]*11,weights=[-1]+[0]*11),
                                       bands=dict(bands=0,totals={"low":(1,8),"high":(8,10)})))

    def test_boundaries(self):
        rows = [dict(p=p,x=[0]*10) for p in (0.,.1,.899999,.9,.95,1.)]
        probs = transfer.calibrate(self.profile,rows,domain="narrative")
        for r,p in zip(rows,probs,strict=True):
            self.assertEqual(r["p"]>=.9,p>=.9)
            self.assertTrue(0<=p<=1)
        self.assertLess(probs[2],.899999)
        self.assertGreater(probs[1],.1)
        self.assertEqual(transfer.calibrate(None,[dict(p=0,x=[])],domain="narrative"),[0])

    def test_scope(self):
        d = dict(answer="west",confidence=.72,index=3)
        for domain,draft,edition in [("academic","","pro"),("reference","","pro"),
                                     ("narrative","west","pro"),("narrative","","std")]:
            self.assertIs(transfer.calibrated_result(d,None,None,None,domain=domain,
                          draft=draft,edition=edition),d)
        with patch.object(transfer.academic,"signals",return_value=[0]*10):
            new = transfer.calibrated_result(d,None,None,self.profile,domain="narrative",
                                             draft="",edition="pro")
        self.assertLess(new["confidence"],d["confidence"])
        self.assertEqual(dict(new,confidence=.72),d)

    def test_invalid_profile(self):
        with self.assertRaises(ValueError):
            transfer.centered([dict(p=.6,x=[0,1]+[0]*8)])
        with self.assertRaises(ValueError):
            transfer.calibrate(dict(self.profile,train="wrong"),[dict(p=.6,x=[0]*10)],domain="narrative")
        with self.assertRaises(ValueError):
            transfer.evaluate("train",self.profile)

    def test_paired(self):
        rows = [dict(id=str(i),x=[1],p=.95,y=i,missing=False) for i in (0,1)]
        self.assertTrue(transfer.retention(rows,rows))
        self.assertFalse(transfer.retention(rows,[dict(r,y=1-r["y"]) for r in rows]))
        with self.assertRaises(ValueError):
            transfer.retention(rows,rows[::-1])


if __name__=="__main__":
    unittest.main()
