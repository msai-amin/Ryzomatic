import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from evidence923 import resolve
from fit923 import apply,isotonic


class Reader:
    def span(self,q,t):
        return {"margin":10,"span":t.split()[0]}

    def nli(self,t,c):
        return dict(entailment=.99,contradiction=.005,neutral=.005)


class StrictTests(unittest.TestCase):
    def decide(self,texts,proposal="",question="Which port?"):
        policy=dict(weights=[4]+[0]*10,cutoff=.55)
        cal=dict.fromkeys(["accuracy","answerable","relevance","entailment","contradiction"],1.)
        result=resolve(Reader(),question,texts,proposal,policy,cal)
        if result["answer"]:
            self.assertIn(result["answer"],texts[result["index"]])
        return result

    def test_verified(self):
        self.assertEqual(self.decide(["London port"],"London")["category"],"Verified")
        self.assertEqual(self.decide(["London port","London port again"])["category"],"Verified")

    def test_supported(self):
        self.assertEqual(self.decide(["London port"],"Paris")["category"],"Supported")

    def test_ambiguous(self):
        result=self.decide(["London port","Lisbon port"])
        self.assertEqual(result["category"],"Ambiguous")
        self.assertEqual(result["answer"],"")
        self.assertEqual([r["index"] for r in result["alternatives"]],[0,1])

    def test_unsupported(self):
        self.assertEqual(self.decide(["Alice hired Bob"],question="Bob hired Alice when?")["category"],"Contradicted")
        self.assertEqual(self.decide(["London port"],question="Which port in 2012?")["category"],"Insufficient")

    def test_repeat_extraction(self):
        result=self.decide(["London port. Additional material."],"Paris")
        self.assertTrue(result["retry"])
        self.assertEqual(result["answer"],"London")

    def test_monotone(self):
        curve=isotonic([(0,0),(.2,1),(.3,0),(.6,1),(.6,0),(1,1)])
        values=[apply(curve,i/100) for i in range(101)]
        self.assertEqual(values,sorted(values))

if __name__=="__main__":
    unittest.main()
