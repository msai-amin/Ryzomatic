"""Fast regression tests; no model downloads or library access."""
import sys, unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from precision925 import corrected, preflight, typed, decide925

class StrictTests(unittest.TestCase):
    query="Bob hired Alice for what role?"
    texts=["Alice hired Bob in 1999. Report A.","Alice hired Bob in 1999. Report B."]

    def test_relationship(self):
        r=decide925(None,self.query,self.texts,"",None,None,None,None,books=["a","b"])
        self.assertEqual((r["category"],r["answer"],r["second"]),("Corrected","Alice hired Bob",1))
        for text in self.texts:
            self.assertIn(r["answer"],text)

    def test_no_single_source_corrections(self):
        self.assertIsNone(corrected(self.query,self.texts,["a","a"]))
        self.assertIsNone(corrected(self.query,self.texts[:1]*2,["a","b"]))
        for trap in ["Bob hired Alice.","It is false that Alice hired Bob.","Did Alice hire Bob?"]:
            self.assertIsNone(corrected(self.query,[self.texts[0],trap],["a","b"]))

    def test_premises(self):
        self.assertTrue(preflight("According to Alice, what worked?","Bob said it worked."))
        self.assertTrue(preflight("How was the effect caused?","Correlation does not imply causation."))
        self.assertTrue(preflight("Which sample weighed 4 kg?","The sample weighed 4 mg."))
        self.assertFalse(preflight("Which sample weighed 4 mg?","The sample weighed 4 mg."))

    def test_answer_types(self):
        self.assertFalse(typed("What year was it?","London"))
        self.assertTrue(typed("How many samples?","seven"))
        self.assertFalse(typed("Who was present?","123"))

if __name__=="__main__": unittest.main()
