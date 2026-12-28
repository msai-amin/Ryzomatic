import sys
import unittest
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import academic933 as trial


class EvidenceCalibration(unittest.TestCase):
    def test_reporting_only(self):
        decision = dict(answer="Paris",index=2,confidence=.7,generated=False,
                        answerability=.8,support=.7,opposition=.2,relevance=.8)
        reader = dict(span="Paris",margin=6,alternatives=["Paris","Rome"],margins=[6,2])
        for ed in ("std","pro"):
            model = trial.profile(ed)
            result = trial.calibrated_result(decision,reader,reader,model,academic=True)
            self.assertEqual(dict(result,confidence=.7),decision)
            self.assertLess(result["confidence"],.9)
            self.assertIs(trial.calibrated_result(decision,None,None,model,academic=False),decision)
            refused = {"answer":"","confidence":0}
            self.assertIs(trial.calibrated_result(refused,None,None,model,academic=True),refused)

    def test_label_and_identity_blind(self):
        rows = [dict(x=[i%2]*10,p=.55,y=i%2,group=i) for i in range(40)]
        model = trial.fit(rows,4)
        original = trial.forecasts(rows,model)
        self.assertGreater(original[1],original[0])
        for r in rows:
            del r["group"], r["y"]
        self.assertEqual(original,trial.forecasts(rows,model))

    def test_tier_and_finiteness(self):
        scores = [0.,.4,.8999999999999999,.9,.97,1.]
        rows = [dict(x=[0.]*10,p=p,y=int(p>=.9)) for p in scores]
        model = trial.fit(rows,1)
        for offset in (-10.,10.):
            model["weights"] = [offset]+[0.]*11
            actual = trial.forecasts(rows,model)
            self.assertEqual([p>=.9 for p in actual],[p>=.9 for p in scores])
        rows[0]["x"][0] = float("nan")
        with self.assertRaises(ValueError):
            trial.forecasts(rows,model)

    def test_annotation_disagreement(self):
        paper = {"full_text":[{"paragraphs":["Opening.","Team results."]}]}
        missing = {"answer":{"unanswerable":True}}
        positive = {"answer":{"unanswerable":False,"extractive_spans":["Team"],
                              "evidence":["Team results."]}}
        item = {"question":"What results?","answers":[missing,positive]}
        self.assertIsNone(trial.example(item,paper))
        item["answers"] = [missing]
        self.assertEqual(trial.example(item,paper),("Team results.",[]))
        item["answers"] = [positive]
        self.assertEqual(trial.example(item,paper),("Team results.",["Team"]))
        positive["answer"]["evidence"] = ["FLOAT SELECTED: Team results."]
        self.assertIsNone(trial.example(item,paper))

    def test_insufficient_groups(self):
        with self.assertRaises(ValueError):
            trial.choose([dict(group=0)]*10)

    @unittest.skipUnless(trial.ARCHIVE.is_file(),"QASPER archive not present")
    def test_document_holdout(self):
        dev = list(trial.academic(False))
        test = list(trial.academic(True))
        self.assertEqual(len(test),550)
        self.assertEqual(len({r[0] for r in test}),312)
        for i in range(4):
            self.assertTrue({r[i] for r in test}.isdisjoint(r[i] for r in dev))


if __name__=="__main__":
    unittest.main()
