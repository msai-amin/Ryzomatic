import sys
import unittest
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import boundary933 as trial
from fit923 import norm
from reference933 import sample


class Boundary(unittest.TestCase):
    def test_constituent_estimate(self):
        reader = {"margin":5,"span":"b"}
        self.assertAlmostEqual(trial.rescore(.45,"a b c d","b",reader,reader,"b"),17/33)
        self.assertAlmostEqual(trial.rescore(.45,"a b c d","b c",reader,reader,"b c"),17/24)
        self.assertEqual(trial.rescore(.91,"a b c d","b",reader,reader,"b"),.91)
        self.assertEqual(trial.rescore(.4,"b","b",{"margin":-1},reader,"b"),.4)
        self.assertEqual(trial.rescore(.4,"north","north",dict(reader,span="west"),reader,"north"),.4)
        long = dict(reader,span="one two three four five six seven eight")
        self.assertEqual(trial.rescore(.4,"west","west",long,dict(reader,margin=-1),"north"),.4)

    def test_preserve_conditions(self):
        full = "routing is characterized by a fixed fee even when idle"
        peer = {"span":full,"margin":4}
        def select(draft):
            return trial.focus("How is routing characterized?",full,full,draft,peer)
        self.assertEqual(select("by a fixed fee even when idle"),"by a fixed fee even when idle")
        self.assertEqual(select("by a fixed fee"),full)

    def test_forecast_limits(self):
        for p in (.01,.4,.6,.7,.89999,.9,.99):
            adjusted = trial.rescore(p,"same","same",{"margin":2,"span":"same"},{"margin":3,"span":"same"},"same")
            self.assertEqual(p>=.9,adjusted>=.9)
            if p>=.7:
                self.assertEqual(p,adjusted)

    @unittest.skipUnless(Path(".build/926/data/dev-v2.0.json").exists(),"local benchmark")
    def test_unused_questions(self):
        batches = [{norm(q["question"]) for q,_,_ in sample(i)} for i in range(5)]
        self.assertEqual([len(b) for b in batches],[64,128,208,200,200])
        self.assertEqual(len(set.union(*batches)),800)


if __name__=="__main__":
    unittest.main()
