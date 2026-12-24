"""Guard the correction and evidence contracts independently of model accuracy."""
import sys,unittest
from pathlib import Path
from unittest.mock import Mock
sys.path.insert(0,str(Path(__file__).resolve().parent))
from precision926 import decide926,preflight,correction
from science926 import statistic

class Policy(unittest.TestCase):
    def test_agreement_needs_distinct_evidence_and_entailment(self):
        verifier=Mock()
        def span(q,t):
            place="Rome" if "Rome" in t else "Paris"
            return dict(span=place,alternatives=[place],margins=[9],margin=9)
        verifier.span.side_effect=span
        verifier.nli.return_value=dict(entailment=.98,neutral=.01,contradiction=.01)
        weights=[5]+[0]*17
        fit=dict(rank=weights,answerable=weights,scale=[4,0,0,0],cutoff=.6)
        def decide(second="Guide: Rome.",digest="b"):
            return decide926(verifier,"Where is the museum?",["The museum is in Rome.",second],
                             "",fit,["1","2"],["a",digest])
        self.assertEqual(decide()["category"],"Verified")
        self.assertEqual(decide(digest="a")["category"],"Supported")
        clash=decide("Guide: Paris.")
        self.assertEqual(clash["category"],"Ambiguous")
        self.assertFalse(clash["answer"])
        self.assertEqual(len(clash["alternatives"]),2)
        verifier.nli.return_value=dict(entailment=.01,neutral=.01,contradiction=.98)
        self.assertEqual(decide()["category"],"Contradicted")
        self.assertFalse(decide()["answer"])

    def test_date_cannot_be_overridden(self):
        q="Bob hired Alice in 2020 for what role?"
        t=["Alice hired Bob in 1999. Report A.","Alice hired Bob in 2005. Report B."]
        result=decide926(None,q,t,"",{},["a","b"],["one","two"])
        self.assertFalse(result["answer"])
        self.assertNotEqual(result["category"],"Corrected")
        self.assertIsNone(correction("Bob hired Alice?",t,["a","b"],["one","two"]))

    def test_independent_fingerprints(self):
        q="Bob hired Alice in 1999?"
        t=["Alice hired Bob in 1999. Report A.","Alice hired Bob in 1999. Report B."]
        books=["a","b"]
        digests=["one","two"]
        result=decide926(None,q,t,"",{},books,digests)
        self.assertEqual(result["category"],"Corrected")
        self.assertEqual(result["answer"],"Alice hired Bob in 1999")
        for txt in t: self.assertIn(result["answer"],txt)
        for b,d in [(books,None),(books,["one","one"]),(["a","a"],digests)]:
            self.assertIsNone(correction(q,t,b,d))
        self.assertIsNone(correction(q,t[:1]*2,books,digests))
        self.assertIsNone(correction(q,t+["Bob hired Alice."],books+["c"],digests+["three"]))

    def test_no_correction_for_negation_or_extra_qualifier(self):
        t=["Alice hired Bob. Company.","Alice hired Bob. Museum."]
        for q in ("Bob hired Alice in 2020?","Bob hired Alice in London?","Bob never hired Alice?"):
            self.assertIsNone(correction(q,t,["a","b"],["one","two"]))

    def test_scientific_scope(self):
        self.assertTrue(preflight("Which treatment helped adults?","Only children participated."))
        self.assertTrue(preflight("Which effect was significant?","The effect was not statistically significant."))
        self.assertTrue(preflight("What caused it?","An observational study found an association."))
        self.assertTrue(preflight("Who weighed 5 mg?","The sample weighed 5 kg."))
        self.assertFalse(preflight("Who weighed 5 mg?","The sample weighed 5 mg."))

    def test_statistics_need_literal_and_unique_support(self):
        for cue,proof,gold in [("p-value","p = 0.012","0.012"),("sample size","n=943","943"),
                ("confidence interval","95% CI: 0.2 to 0.6","0.2 to 0.6"),
                ("hazard ratio","HR = 1.34","1.34"),("p-value","p<0.05",""),
                ("odds ratio","OR=0.5 and OR=1.2","")]:
            self.assertEqual(statistic(cue,proof),gold)

if __name__=="__main__": unittest.main()
