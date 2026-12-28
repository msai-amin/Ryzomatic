import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0,str(Path(__file__).resolve().parent))
import consistency933 as c
import reference933


class Consistency(unittest.TestCase):
    def test_scope(self):
        line = "120 residents were displaced in York."
        for verb in ("displaced","slain","killed"):
            issue = c.relation_issue(f"How many students were {verb} in York?",line,"120",line)
            self.assertIn("not specifically students",issue)
            self.assertIn(line,issue)
        self.assertFalse(c.relation_issue("How many residents were displaced?",line,"120",line))

    def test_boundary(self):
        q = "How are the estimates supported?"
        span = "estimates are supported by survey data"
        self.assertTrue(c.supported_boundary(q,span,span,"by survey data",{}))
        self.assertFalse(c.supported_boundary(q,span,span,"by assumptions",{}))

    def test_isolation(self):
        reader = dict(span="York",margin=3)
        v = SimpleNamespace(span=lambda *_:reader,secondary=lambda *_:reader,
                            nli=lambda *_:dict(entailment=.94))
        def check(draft):
            return c.isolated(v,"Which city grew?","York grew. It prospered.",
                              "York grew.",reader,reader,draft,"York")
        self.assertTrue(check("York"))
        self.assertFalse(check("Leeds"))
        v.nli = lambda *_:dict(entailment=.01)
        self.assertFalse(check("York"))

    def test_corroboration(self):
        reader = dict(span="York",alternatives=["York","London"],margins=[4,2],margin=4)
        for draft in ("","Yorkshire"):
            self.assertEqual(c.corroborate(.5,True,reader,reader,draft),.5)
        self.assertEqual(c.corroborate(.9,True,reader,reader,"York"),.9)
        self.assertLess(c.corroborate(.8999999,True,reader,reader,"York"),.9)

    @unittest.skipUnless(Path(".build/926/data/dev-v2.0.json").exists(),"local benchmark")
    def test_split(self):
        a,b = [{q["id"] for q,_,_ in reference933.sample(i)} for i in (0,1)]
        self.assertEqual((len(a),len(b)),(64,128))
        self.assertFalse(a & b)

    @unittest.skipUnless(Path(".build/922/proModels").exists(),"local Pro models")
    def test_conflicting_annotations(self):
        from blind933 import packet,IDS
        from score928 import Verifier,load,decide928
        v = Verifier(".build/922/proModels",".build/ranker92")
        v.models["secondary"] = Verifier(".build/921").models["qa"]
        fit,gate,profiles = map(load,["confidence927-pro.json","verifier928-pro.json","span933-pro.json"])
        annotations = [q for article in load(".build/926/data/dev-v2.0.json")["data"]
                       for page in article["paragraphs"] for q in page["qas"] if q["id"] in IDS]
        self.assertEqual(sorted(q["is_impossible"] for q in annotations),[False,True])
        reasons = set()
        for key,item in packet().items():
            if key not in IDS:
                continue
            q,t = item["question"],item["passage"]
            a,b = v.span(q,t),v.secondary(q,t)
            for proposal in ("",a["span"]):
                d = decide928(v,q,[t],proposal,fit,gate,reader=a,second=b,
                              profiles=profiles,strict30=True,trial=c)
                self.assertFalse(d["answer"])
                self.assertEqual(d["confidence"],0)
                self.assertIn("Protestants, not specifically Huguenots",d["reason"])
                quote = d["reason"].partition("Evidence: ")[2]
                self.assertTrue(quote and quote in t)
                reasons.add(d["reason"])
        self.assertEqual(len(reasons),1)


if __name__=="__main__":
    unittest.main()
