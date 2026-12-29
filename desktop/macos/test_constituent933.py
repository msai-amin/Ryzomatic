import unittest
from pathlib import Path

import aligned933
import constituent933 as trial


class Constituent(unittest.TestCase):
    @unittest.skipUnless(Path(".build/933/constituent-pro.csv").exists(),"local replay")
    def test_blind_packets(self):
        from audit_spans933 import packet
        first,second = packet(),packet(True)
        self.assertEqual((len(first),len(second)),(4,15))
        self.assertEqual(len({row["question"] for row in first+second}),19)
        for row in first+second:
            self.assertEqual(set(row),{"source","question"})

    def select(self,q,span,peer,draft=None,text=None,margin=4):
        return trial.constituent(q,text or span,span,span if draft is None else draft,
                                 {"span":peer,"margin":margin})

    def test_measurements(self):
        span = "100 m (328 ft)"
        self.assertEqual(self.select("How high is the tower?",span,span),"100 m")
        self.assertEqual(self.select("How high is the tower in feet?",span,span),span)
        self.assertEqual(self.select("How high is it?",span,span,margin=-2),span)
        interval = "100 m (95% CI 80-120 m)"
        self.assertEqual(self.select("How high is the tower?",interval,interval),interval)

    def test_period(self):
        q = "For how many years was the site occupied?"
        self.assertEqual(self.select(q,"60","60",text="at least 60 years"),"at least 60 years")
        self.assertEqual(self.select(q,"60","60",text="60 months or at least 60 years"),"60")

    def test_coordination(self):
        q = "A deficit was associated with which groups?"
        text = "A and B both showed a deficit."
        self.assertEqual(self.select(q,"A","A and B",text=text),"A and B")
        self.assertEqual(self.select(q,"A","A and B",text="A and B differed."),"A")

    def test_cloze(self):
        span = "the higher the dose, the larger the response is expected to be"
        q = "The higher the dose, the larger the response is?"
        fill = "expected to be"
        self.assertEqual(self.select(q,span,fill,fill),fill)
        self.assertEqual(self.select(q.replace("larger","smaller"),span,fill,fill),span)

    def test_gloss(self):
        span = "Travel vouchers – a subsidy – were offered, except in June"
        self.assertEqual(self.select("What did they offer?",span,"Travel vouchers"),"Travel vouchers")
        self.assertEqual(self.select("What did they charge?",span,"Travel vouchers"),span)

    def test_unconfirmed_boundary(self):
        a = {"span":"due to the long walk","margin":5}
        b = {"span":"long walk","margin":4}
        self.assertEqual(aligned933.rescore(.61,"the long","the long",a,b,a["span"]),.61)
        self.assertEqual(trial.phrase_confidence(.95,"long walk",a,b,""),.95)
        self.assertEqual(trial.phrase_confidence(.45,"walk",a,b,""),.45)
        self.assertAlmostEqual(trial.phrase_confidence(.45,"long walk",a,b,""),325/481)

    def test_peer_and_draft(self):
        a = {"span":"oxygen","margin":3}
        b = {"span":"oxygen gas","margin":3}
        score = aligned933.rescore
        self.assertGreater(score(.5,b["span"],b["span"],a,b,b["span"]),.5)
        self.assertEqual(score(.5,b["span"],b["span"],a,b,""),.5)
        self.assertEqual(score(.91,b["span"],b["span"],a,b,b["span"]),.91)

    def test_prior_four_shapes(self):
        cases = [
            ("What did Mae decide?", "She decided that costs would rise",
             "that costs would rise","costs would rise"),
            ("How is pressure characterized?", "pressure is characterized by force per area",
             "by force per area","force per area"),
            ("What bridge was built by Dee?", "The North bridge was built by Dee",
             "North bridge","North bridge"),
            ("How much longer was it?", "3 km (1.86 mi)", "3 km","3 km (1.86 mi)"),
        ]
        for q,span,draft,peer in cases:
            text = "Mae reported: "+span+" longer than before."
            self.assertEqual(trial.focus(q,text,span,draft,dict(span=peer,margin=5)),draft)
            self.assertEqual(trial.focus(q,text,span,draft,dict(span=peer,margin=-5)),span)
