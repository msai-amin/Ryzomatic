import contextlib
import io
import math
import unittest
from unittest.mock import patch

import interval933 as trial
import reserve933


def development():
    return [dict(source=source,doc=f"{source}-{i}",y=int(i<hits),p=.88)
            for source,hits in (("general",7),("reference",5),("narrative",2))
            for i in range(10)]


class IntervalTest(unittest.TestCase):
    def test_never_transfers_the_nested_bonus(self):
        primary = dict(span="green light",margin=3)
        peer = dict(span="light",margin=2)
        for span in ("green light","light"):
            args = (.88,span,span,primary,peer,"light")
            self.assertGreater(trial.draftgate933.rescore(*args),.88)
            self.assertEqual(trial.rescore(*args),trial.LIMIT)
        self.assertEqual(trial.paired_score(.72,.89,None,trial.LIMIT),.72)
        self.assertEqual(trial.paired_score(.88,.88,None,trial.LIMIT),.88)
        self.assertEqual(trial.paired_score(.88,.89,None,trial.LIMIT),trial.LIMIT)

    def test_no_draft_disagreement_or_missing_peer(self):
        a = dict(span="target",margin=1)
        for peer,draft in ((a,""),(a,"unrelated"),(None,"target"),(dict(a,margin=0),"target")):
            args = (.89,"target","target",a,peer,draft)
            self.assertEqual(trial.rescore(*args),trial.fallback933.rescore(*args))
        self.assertFalse(trial.draftgate933.eligible("target",a,a,"retarget"))

    def test_never_changes_tiers_or_raises_confidence(self):
        saturated = math.nextafter(.9,0.)
        self.assertEqual(trial.adjust(saturated,True,.80),saturated)
        self.assertEqual(trial.adjust(math.nextafter(saturated,0.),True,.80),.80)
        for i in range(101):
            p = i/100
            adjusted = trial.adjust(p,True,.80)
            self.assertLessEqual(adjusted,p)
            self.assertEqual(adjusted>=.9,p>=.9)
            self.assertEqual(trial.adjust(p,False,.8),p)
            if p>=.9:
                self.assertEqual(adjusted,p)
        for bad in (-1,1.01,math.nan,math.inf):
            with self.assertRaises(ValueError):
                trial.adjust(bad,True,.75)
            with self.assertRaises(ValueError):
                trial.adjust(.6,True,bad)

    def test_most_permissive_source_and_document_weighting(self):
        rows = development()
        limit = trial.fit(rows)
        self.assertAlmostEqual(limit,.8922107125137881)
        self.assertEqual(trial.fit(rows+rows[:1]*100),limit)
        self.assertEqual(trial.fit(reversed(rows)),limit)
        self.assertGreater(trial.fit(rows[:20]+[dict(r,y=1) for r in rows[20:]]),limit)

    def test_requires_independent_sources(self):
        rows = development()
        for invalid in (rows[:20],rows[:24],rows+[dict(rows[0],source="reference")],
                        rows+[dict(rows[0],y=2)],rows+[dict(rows[0],doc="")]):
            with self.assertRaises(ValueError):
                trial.fit(invalid)

    def test_each_document_excluded_from_one_fit(self):
        rows = development()
        calls = []
        def estimate(batch):
            calls.append({r["doc"] for r in batch})
            return .89
        with patch.object(trial,"fit",side_effect=estimate),contextlib.redirect_stdout(io.StringIO()):
            self.assertTrue(trial.validate(rows+rows[::3]))
        self.assertEqual(len(calls),5)
        for row in rows:
            self.assertEqual(sum(row["doc"] in train for train in calls),4)

    def test_any_failed_baseline_blocks_and_all_are_scored(self):
        with patch.object(trial.holdout933,"compare",side_effect=[True,False,True,True]) as compare, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(trial.compare("batch",[[],[],[]],{},{}))
            self.assertEqual(compare.call_count,4)

    def test_reserve_requires_paired_distinct_questions(self):
        data = {name:([[dict(id=str(i)) for i in range(reserve933.SIZE)]]*3,{})
                for name in ("reference","narrative","science")}
        with patch.object(reserve933.blend933,"checked",return_value=data):
            with self.assertRaises(ValueError):
                reserve933.snapshots()

    @unittest.skipUnless(reserve933.RESULTS.exists(),"local generator snapshots unavailable")
    def test_held_out_membership_and_tiers(self):
        for domain,(results,evidence) in reserve933.snapshots().items():
            rows = trial.calibrate933.adjusted(results,evidence,trial.LIMIT,trial.paired_score)
            self.assertEqual(len(rows),96)
            answerable = sum(r["attempted"] or not r["answer"] and not r["refusal"] for r in rows)
            self.assertEqual(answerable,96 if domain=="science" else 48)
            for r,b in zip(rows,results[1],strict=True):
                self.assertLessEqual(r["confidence"],b["confidence"])
                self.assertEqual(r,dict(b,confidence=r["confidence"]))
                self.assertEqual(r["confidence"]>=.9,b["confidence"]>=.9)
