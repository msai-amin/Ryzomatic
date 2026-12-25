"""Small deterministic tests for policy, uncertainty and evaluation isolation."""
import sys,unittest
from pathlib import Path
from unittest.mock import Mock
sys.path.insert(0,str(Path(__file__).resolve().parent))
from precision927 import decide927,preflight
from science927 import statistic,scope
from benchmark927 import validate,digest,normalized,QUOTAS
from release927 import clean

class Strict(unittest.TestCase):
    def setUp(self):
        self.v=Mock()
        def span(_,text):
            name="Rome" if "Rome" in text else "Paris"
            return dict(span=name,margin=9,alternatives=[name],margins=[9])
        self.v.span.side_effect=span
        self.v.nli.return_value=dict(entailment=.95,neutral=.04,contradiction=.01)
        w=[5]+[0]*22
        self.fit={"general":dict(rank=w,answerable=w,floor=1,minimum=.5,calibration={"curve":1})}
    def decide(self,*texts,proposal="",digests=None):
        return decide927(self.v,"Where is the museum?",list(texts),proposal,self.fit,
                         [str(i) for i in range(len(texts))],digests)
    def test_reader_protection(self):
        result=self.decide("The museum is in Rome. The catalog is in Paris.",proposal="Paris")
        self.assertEqual(result["answer"],"Rome")
        self.assertFalse(result["generated"])
        self.assertTrue(result["audit"])
    def test_distinct_sources_only(self):
        texts=("The museum is in Rome.","Another guide lists the museum in Rome.")
        self.assertEqual(self.decide(*texts,digests=["a","a"])["category"],"Supported")
        self.assertEqual(self.decide(texts[0],texts[0],digests=["a","b"])["category"],"Supported")
        result=self.decide(*texts,digests=["a","b"])
        self.assertEqual(result["category"],"Verified")
        self.assertNotEqual(result["index"],result["second"])
        self.assertEqual(self.decide(texts[0],"The museum is in Paris.")["category"],"Ambiguous")
    def test_contradiction_scope(self):
        self.v.nli.return_value=dict(entailment=.01,neutral=.01,contradiction=.98)
        self.assertEqual(self.decide("The museum is in Rome.")["answer"],"Rome")
        d=self.decide("The museum is not in Rome.")
        self.assertFalse(d["answer"])
        self.assertEqual(d["category"],"Contradicted")
    def test_missing_premise(self):
        for q,t in [("Who did Bob hire Alice to assist?","Alice hired Bob."),
                    ("Bob was hired by Alice?","Bob hired Alice."),
                    ("Who weighed 40 kg?","The sample weighed 40 mg."),
                    ("Which study enrolled adults?","It enrolled children.")]:
            self.assertTrue(preflight(q,t),q)
        self.assertTrue(scope("Which factor caused it?","Only an association was reported."))
    def test_bounds_and_conflicts(self):
        self.assertEqual(statistic("p-value","p = 0.032"),("0.032",""))
        self.assertEqual(statistic("relative risk","RR=1.41"),("1.41",""))
        self.assertTrue(statistic("p-value","p < 0.05")[1])
        self.assertTrue(statistic("hazard ratio","HR=0.7 and HR=1.8")[1])
    def test_no_untraced_span(self):
        self.assertFalse(self.decide("The museum has an archive.")["answer"])
        with self.assertRaises(ValueError): self.decide("Rome.",digests=["a","b"])

class Gate(unittest.TestCase):
    def test_no_fallback_credit(self):
        log="Saved both files: true\nSuccessful launches: 1 of 1\nEXIT 0 ORPHANS 0"
        self.assertTrue(clean(log,1))
        self.assertFalse(clean("Fallback: Command-W\n"+log,1))
        self.assertFalse(clean(log.replace("ORPHANS 0","ORPHANS 1"),1))
    def test_no_learning_material_in_evaluation(self):
        self.assertEqual(sum(QUOTAS.values()),10000)
        text="This museum is in Rome."
        row=dict(id="case",task="answerable",question="Where?",reviewed=True,
                 sources=[dict(document="0"*64,text=text)],answers=["Rome"])
        with self.assertRaisesRegex(ValueError,"reused evidence"):
            validate([row],set(),{digest(normalized(text).encode())})
        with self.assertRaisesRegex(ValueError,"reused question"):
            validate([row],{"where?"},set())
        with self.assertRaisesRegex(ValueError,"Wrong task counts"):
            validate([row],set(),set())

if __name__=="__main__": unittest.main()
