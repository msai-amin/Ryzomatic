import unittest
from arbitrate import choose, options, premise


class Stub:
    def span(self, question, text):
        return dict(span=text.split()[0],margin=8)
    def nli(self, text, claim):
        return dict(entailment=.95,neutral=.05,contradiction=0)


class PolicyTests(unittest.TestCase):
    def test_unrelated_negative(self):
        self.assertFalse(premise("Where is the museum?", "It is in London. No tickets needed.", "London"))
        self.assertTrue(premise("Where is the museum?", "It is not in London.", "London"))

    def test_numbers(self):
        self.assertTrue(premise("What weighed 3 mg?", "The apple weighed 3 g.", "apple"))
        self.assertTrue(premise("Who arrived in 2001?", "Lee arrived in 2000.", "Lee"))

    def test_candidate_provenance(self):
        rows = options(Stub(),"Which port?",["London port","Lisbon port"],"Paris")
        self.assertEqual([(r["index"],r["span"]) for r in rows],[(0,"London"),(1,"Lisbon")])
        policy = dict(weights=[3]+[0]*10,cutoff=.55)
        self.assertEqual(choose(rows,policy)["answer"],"")
        self.assertEqual(choose(rows[1:],policy)["index"],1)
        self.assertEqual(choose([],policy)["answer"],"")

    def test_generator_can_win(self):
        rows = options(Stub(),"Which port?",["London or Lisbon port"],"Lisbon")
        policy = dict(weights=[0,0,3]+[0]*8,cutoff=.55)
        self.assertEqual(choose(rows,policy)["answer"],"Lisbon")
        rows[1]["conflict"] = "Contradictory evidence"
        self.assertEqual(choose(rows,policy)["answer"],"")


if __name__ == "__main__":
    unittest.main()
