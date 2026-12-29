import math
import unittest
from unittest.mock import Mock

import counter933 as source
import counterfit933 as trial


def pair():
    return [dict(followed=True,margin=3.,removed=-1.),
            dict(followed=True,margin=4.,removed=2.)]


class Interventions(unittest.TestCase):
    def test_unique_span_and_negative_control(self):
        text = "There were 14 kg of samples. The batch was sealed."
        changed = source.intervention("How much?",text,"14 kg")
        self.assertEqual(changed,("25 kg","There were 25 kg of samples. The batch was sealed.",
                                  "The batch was sealed."))
        for span in ("4 kg","14 k","15 kg",""):
            self.assertIsNone(source.intervention("How much?",text,span))
        self.assertIsNone(source.intervention("Who?","Lee met lee.","Lee"))
        self.assertIsNone(source.intervention("Who met Cedar?","Lee spoke.","Lee"))

    def test_no_proof_without_both_perturbations(self):
        v = Mock()
        v.span.return_value = v.secondary.return_value = dict(span="Cedar",margin=4)
        one = source.probe(v,"Who?","Lee spoke.","Lee")
        self.assertFalse(trial.verified(one,True,1.))
        self.assertEqual(v.span.call_count,1)
        for field,value in (("followed",False),("margin",0),("margin",math.nan),
                            ("removed",None),("removed",math.inf),("removed",1)):
            test = pair()
            test[0][field] = value
            self.assertFalse(trial.verified(test,True,1.))
        test = pair()
        test[1]["removed"] = 5
        self.assertTrue(trial.follows(test))
        self.assertFalse(trial.verified(test,True,1.))
        self.assertFalse(trial.verified(pair(),False,1.))
        self.assertFalse(trial.verified(pair(),True,0.))
        self.assertTrue(trial.verified(pair(),True,1.))

    def test_live_inference_uses_unedited_answer(self):
        v = Mock()
        v.relevance.return_value = 2.
        for reader in (v.span,v.secondary):
            reader.side_effect = [dict(span="Cedar",margin=3.),dict(span="",margin=-1.)]
        q,text = "Who spoke?","Lee spoke. The event ended."
        d = dict(answer="Lee",confidence=.55,category="Supported",evidence="Lee spoke.")
        a = dict(span="Lee",margin=2.)
        new = trial.live(v,q,text,a,d,True,.75)
        self.assertEqual(new,dict(d,confidence=.75))
        self.assertEqual(d["confidence"],.55)
        for reader in (v.span,v.secondary):
            self.assertEqual([c.args[1] for c in reader.call_args_list],
                             ["Cedar spoke. The event ended.","The event ended."])

    def test_protected_paths_and_tiers(self):
        for span,p,draft in (("",.4,True),("Lee",.9,True),("Lee",.6,False)):
            d = dict(answer=span,confidence=p)
            self.assertIs(trial.live(None,"","",None,d,draft,.8),d)
        for p in (0.,.65,.77,.9,.99,1.):
            self.assertEqual(trial.forecast(p,False,.8),p)
            raised = trial.forecast(p,True,1.)
            self.assertGreaterEqual(raised,p)
            self.assertEqual(raised>=.9,p>=.9)
        for bad in (-.1,1.01,math.nan):
            with self.assertRaises(ValueError):
                trial.forecast(bad,True,.7)

    def test_paired_literal_and_score_required(self):
        x = {"k":dict(answer="abc",x=dict(full0_match=True,relevance=1.))}
        control = {"k":dict(answer="abc",test=pair(),p=.6)}
        self.assertTrue(trial.lookup("k",.6,"abc",x,control))
        for p,answer,tests in ((.5,"abc",control),(.6,"xyz",control),(.6,"abc",{})):
            with self.assertRaises(ValueError):
                trial.lookup("k",p,answer,x,tests)

    def test_fit_weights_each_document_once(self):
        data = [("source",str(i),.5,int(i!=0),True) for i in range(5)]
        self.assertEqual(trial.fit(data),5/7)
        self.assertEqual(trial.fit(data+data[:1]*30),trial.fit(data))
        self.assertLess(trial.fit(data,conservative=True),trial.fit(data))
        with self.assertRaises(ValueError):
            trial.fit(data[:-1]+[("source","unused",.5,1,False)])

    def test_headroom_is_an_optimistic_bound(self):
        rows = [dict(id="a",exact=1,confidence=.3),dict(id="b",exact=1,confidence=.4)]
        room,bound = trial.ece_lower_bound(rows,{"a"})
        self.assertAlmostEqual(room,.6)
        self.assertAlmostEqual(bound,.35)
        for score in (.3,.5,.7,.899):
            self.assertGreaterEqual(trial.release933.ece([dict(rows[0],confidence=score),rows[1]]),bound)

    @unittest.skipUnless(source.RESULTS.exists(),"independent generator cache unavailable")
    def test_new_holdout_membership(self):
        groups = source.snapshots()
        self.assertEqual([len(groups[n][0][0]) for n in ("reference","narrative","science")],
                         [40,64,64])
        ids = {r["id"] for results,_ in groups.values() for r in results[0]}
        earlier = {r["id"] for rs,_ in trial.reserve933.snapshots().values() for r in rs[0]}
        self.assertFalse(ids & earlier)
        self.assertEqual(len(ids),168)
