import sys
import unittest
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import scope933 as scope


class ScopeTests(unittest.TestCase):
    def test_title_requires_full_name(self):
        self.assertTrue(scope.title_context("When did New York grow?", "New York"))
        self.assertFalse(scope.title_context("When did York grow?", "New York"))
        self.assertFalse(scope.title_context("Where is Yorktown?", "York"))
        self.assertFalse(scope.title_context("Where is York?", ""))
        self.assertTrue(scope.title_context("Where is York?", "York, England"))
        self.assertFalse(scope.title_context("Where is York, Maine?", "York, England"))

    def test_scope(self):
        for question,span,weak,strong in [
            ("When samples are stored correctly what happens?", "stable",
             "Samples remain stable.", "When stored correctly, samples remain stable."),
            ("How many residents were displaced?", "120",
             "120 visitors were displaced.", "120 residents were displaced."),
            ("What type of education is provided?", "public",
             "There are two public schools.", "Public education is provided.")]:
            with self.subTest(question=question):
                self.assertTrue(scope.relation_issue(question,weak,span,weak))
                self.assertFalse(scope.relation_issue(question,strong,span,strong))

    def test_tier(self):
        for agrees in [True,False]:
            reader = dict(span="North",margin=6)
            self.assertEqual(scope.compact(.9,agrees,reader),.9)
            self.assertLess(scope.compact(.899999,agrees,reader),.9)
            self.assertGreater(scope.compact(.5,agrees,reader),.5)
            self.assertEqual(scope.compact(.5,agrees,dict(reader,margin=1)),.5)

    def test_population_scope_is_invariant_to_synonyms(self):
        line = "120 residents were killed in the city."
        for verb in ("killed","slain"):
            question = f"How many students were {verb} in the city?"
            self.assertTrue(scope.relation_issue(question,line,"120",line))

    @unittest.skipUnless(Path(".build/926/data/dev-v2.0.json").exists(),"local benchmark")
    def test_holdouts(self):
        from holdout933 import sample,norm
        sets = [{norm(q["question"]) for q,_,_ in sample(batch)} for batch in range(3)]
        self.assertEqual(len(set.union(*sets)),1200)


if __name__=="__main__":
    unittest.main()
