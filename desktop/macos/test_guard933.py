import sys
import unittest
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import guard933 as guard
from focus933 import focus
from reference933 import sample


class Guard(unittest.TestCase):
    def setUp(self):
        self.reader = dict(span="East",margin=5,alternatives=["East","North"],margins=[5,3])

    def test_scope(self):
        for p in (.8,.85,.9,.99):
            self.assertEqual(guard.corroborate(p,True,self.reader,self.reader,"East"),p)
        self.assertEqual(guard.corroborate(.35,True,self.reader,self.reader,""),.35)
        self.assertLessEqual(guard.corroborate(.79,True,self.reader,self.reader,"East"),.8)

    def test_disputed(self):
        peer = dict(self.reader,span="North")
        self.assertEqual(guard.corroborate(.76,False,self.reader,peer,"East Ridge"),.76)
        peer["margin"] = -1
        self.assertEqual(guard.corroborate(.52,False,self.reader,peer,"East"),.52)

    def test_pool(self):
        peer = dict(self.reader,span="North")
        self.assertGreater(guard.corroborate(.3,False,self.reader,peer,"South"),.3)
        weak = dict(self.reader,margin=1)
        self.assertEqual(guard.corroborate(.3,False,weak,peer,"South"),.3)

    @unittest.skipUnless(Path(".build/926/data/dev-v2.0.json").exists(),"local benchmark")
    def test_disjoint_questions(self):
        from fit923 import norm
        batches = [{norm(q["question"]) for q,_,_ in sample(i)} for i in range(3)]
        self.assertEqual(list(map(len,batches)),[64,128,208])
        self.assertEqual(len(set.union(*batches)),400)


class Focus(unittest.TestCase):
    def test_decision_preserves_conditions(self):
        q = "What did Ella decide?"
        text = "Ella spoke. She decided that the work can start if approved."
        full = text.split(". ")[1][:-1]
        peer = dict(span="the work can start if approved",margin=2)
        draft = "that "+peer["span"]
        self.assertEqual(focus(q,text,full,draft,peer),draft)
        self.assertEqual(focus(q,text,full,"that the work can start",peer),full)
        self.assertEqual(focus(q,text,full,draft,dict(peer,margin=-1)),full)

    def test_units(self):
        q = "How much higher was it?"
        span = "20 m (66 ft)"
        peer = dict(span=span,margin=2)
        self.assertEqual(focus(q,span+" higher than before",span,"20 m",peer),"20 m")
        self.assertEqual(focus(q,span+" above the baseline",span,"20 m",peer),span)

    def test_subject(self):
        q = "What system was built by the team?"
        span = "The EAST system was a control system built by the team"
        peer = dict(span="EAST system",margin=2)
        self.assertEqual(focus(q,span,span,"EAST system",peer),"EAST system")
        self.assertEqual(focus(q,span,span,"control system",peer),span)


if __name__=="__main__":
    unittest.main()
