import unittest

import ceiling933 as trial
import weak933


def row(p,**values):
    return dict(dict(confidence=p,id="1",document="article",exact=1,answer="yes"),**values)


class WeakScores(unittest.TestCase):
    def test_clip_only_a_boost(self):
        for cap,expected in ((0,.4),(.5,.5),(.8,.65)):
            self.assertEqual(trial.adjust(row(.4),row(.65),cap),row(expected))
        for before,after in [(row(.4),row(.6,answer="another")),
                             (row(.9),row(.94)),(row(.6),row(.45)),
                             (row(0,answer=""),row(0,answer=""))]:
            self.assertIs(trial.adjust(before,after,.1),after)

    def test_integrity(self):
        for bad in [row(.95),row(float("nan")),row(.6,id="another")]:
            with self.assertRaises(ValueError):
                trial.adjust(row(.45),bad,.5)
        with self.assertRaises(ValueError):
            trial.adjust(row(.45),row(.6),float("nan"))
        with self.assertRaises(ValueError):
            trial.score(([row(.3)],[]),.6)

    def test_equal_document_weight(self):
        a = [row(.45),row(.4,id="2",exact=0),row(.8,id="3")]
        b = [dict(r,confidence=.67) for r in a]
        self.assertEqual(trial.stats((a,b)),{"article":.5})
        with self.assertRaises(ValueError):
            trial.fit({"reference":{"same":1},"narrative":{"same":1}})
        with self.assertRaises(ValueError):
            trial.fit({"reference":{"a":1}})
        fit = trial.fit({"reference":dict(a=1,b=1,c=1),"narrative":dict(d=0,e=0)})
        self.assertLess(fit["narrative"],fit["reference"])
        self.assertGreater(fit["narrative"],0)
        self.assertLess(fit["reference"],1)

    def test_split_does_not_depend_on_labels_or_order(self):
        rows = [({"answers":[i]},str(i),str(i//2)) for i in range(60)]
        def membership(rows):
            return {k:{t for _,_,t in v} for k,v in weak933.partition(rows).items()}
        parts = membership(rows)
        self.assertEqual(parts,membership([({},x,t) for _,x,t in reversed(rows)]))
        self.assertFalse(parts["development"] & parts["validation"])
        self.assertEqual(len(parts["validation"]),10)
