import math
import unittest
from unittest.mock import patch

import calibrate933 as trial
import support933


def evidence(**changes):
    x = dict(isolated=1,draft_match=1,full0_match=1,full1_match=0,
             local0_match=1,local1_match=1,local0_gap=.4,local1_gap=.5,
             relevance=1.,conflict=.1,quoted_conflict=.1)
    return dict(x,**changes)


class EvidenceCalibration(unittest.TestCase):
    def setUp(self):
        self.model = {"support:2":{"bound":.68},"conflict:2":{"bound":.33}}

    def test_additional_support(self):
        self.assertEqual(trial.forecast(.4,evidence(),self.model),.68)
        self.assertEqual(trial.forecast(.8,evidence(),self.model),.8)
        for change in (dict(isolated=0),dict(relevance=0),dict(local0_match=0),
                       dict(local1_match=0),dict(draft_match=0)):
            self.assertEqual(trial.forecast(.4,evidence(**change),self.model),.4)

    def test_requires_both_conflicts_and_both_competing_spans(self):
        x = evidence(local0_gap=-.4,local1_gap=-.1,conflict=.9,quoted_conflict=.8,
                     local0_match=0,local1_match=0)
        self.assertEqual(trial.forecast(.8,x,self.model),.33)
        self.assertEqual(trial.forecast(.2,x,self.model),.2)
        for field in ("conflict","quoted_conflict","local0_gap","local1_gap"):
            self.assertEqual(trial.forecast(.8,dict(x,**{field:0}),self.model),.8)

    def test_protected_decisions(self):
        for p,answer,draft in ((.91,"text","text"),(.9,"text","text"),(.4,"","text"),
                               (.4,"text",""),(.4,"text","absent")):
            row = dict(answer=answer,confidence=p)
            self.assertIs(trial.calibrated(row,None,"Q","text",draft,None,None,self.model),row)
        self.assertEqual(trial.forecast(.42,None,self.model),.42)
        self.assertLess(trial.forecast(.88,evidence(),{"support:2":{"bound":1.}}),.9)

    def test_raw_and_cached_paths_agree(self):
        row = dict(id="id",answer="text",confidence=.4,exact=0,refusal=False)
        with patch.object(trial,"signals",return_value=evidence()):
            raw = trial.calibrated(row,None,"Q","text","text",None,None,self.model)
        cached = {"id":dict(answer="text",p=.4,x=evidence())}
        self.assertEqual(trial.adjusted(([row],[row],[row]),cached,self.model),[raw])
        self.assertEqual(raw,dict(row,confidence=.68))
        self.assertEqual(row["confidence"],.4)

    def test_unpaired_inputs_fail_closed(self):
        row = dict(id="id",answer="text",confidence=.4)
        changed = dict(row,confidence=.6)
        for features in ({},{"id":dict(answer="wrong",p=.4)},{"id":dict(answer="text",p=.3)}):
            with self.assertRaises(ValueError):
                trial.adjusted(([row],[row],[changed]),features,self.model)
        with self.assertRaises(ValueError):
            trial.adjusted(([row],[row],[dict(row,answer="other")]),{},self.model)
        for value in (-.2,1.1,math.nan):
            with self.assertRaises(ValueError):
                trial.forecast(value,evidence(),self.model)
            with self.assertRaises(ValueError):
                trial.forecast(.3,evidence(isolated=value),self.model)

    def test_one_vote_per_document_and_minimum_support(self):
        samples = [dict(document=str(i),x=evidence(),y=int(i>0)) for i in range(5)]
        self.assertEqual(trial.fit(samples[:4]*10),{})
        model = trial.fit(samples)
        self.assertEqual(model["support:2"]["documents"],5)
        self.assertLess(model["support:2"]["bound"],.8)
        self.assertEqual(trial.fit(samples+samples[:1]*100),model)

    def test_training_does_not_consume_replay_or_validation_labels(self):
        a = dict(id="new",query="ok",p=.45,document="doc",x=evidence(),y=1)
        b = dict(a,id="duplicate",query="seen")
        with patch.object(trial,"cache",return_value={"new":a,"duplicate":b}) as cache, \
                patch.object(trial,"replay_questions",return_value=["seen"]), \
                patch.object(trial,"gate_scores",return_value={"new":.55}), \
                patch.object(trial.blend933,"snapshots",return_value={}) as snapshots:
            self.assertEqual(trial.training(),[dict(a,p=.55)])
            cache.assert_called_once_with("925")
            snapshots.assert_called_once_with("development")

    @unittest.skipUnless((trial.ROOT/"support-science-results.json").exists(),"offline corpus unavailable")
    def test_science_manifest(self):
        import json
        rows = support933.science()
        self.assertEqual(len(rows),200)
        self.assertEqual(len({trial.key(t) for _,t,_ in rows}),200)
        self.assertEqual(len({trial.key(q["question"]) for q,_,_ in rows}),200)
        self.assertTrue(all(q["answers"][0]["text"] in t for q,t,_ in rows))
        self.assertEqual(trial.digest(json.dumps(rows,sort_keys=True)),support933.SCIENCE_MANIFEST)
