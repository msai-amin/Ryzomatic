import sys
import unittest
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import candidate933 as candidate


class Recovery(unittest.TestCase):
    def test_scope(self):
        for question,span,weak,strong in [
            ("What category covers these?", "lakes","They include lakes.","The category is lakes."),
            ("What is another name for motors?", "electric motors",
             "We test electric motors.","Motors are also called electric motors."),
            ("How is this explained?", "based on theory",
             "It varies based on theory, but is described as a loop.","It is based on theory.")]:
            with self.subTest(question=question):
                self.assertTrue(candidate.relation_issue(question,weak,span,weak))
                self.assertFalse(candidate.relation_issue(question,strong,span,strong))

    def test_apposition_needs_peer_and_literal_alternative(self):
        name = "Alex Ray"
        full = name+", 3rd Baron of Tern"
        primary = dict(span=full,margin=8,alternatives=[full,name],margins=[8,7])
        def choose(text,margin):
            peer = dict(span=name,margin=margin,alternatives=[name],margins=[margin])
            return candidate.refine(None,"Who purchased it?",text,primary,
                                    {full:1,name:1},peer,full)["span"]
        self.assertEqual(choose("Sold to "+full,4),name)
        self.assertEqual(choose("Sold to "+full,-1),full)
        self.assertEqual(choose("Sold by "+full,4),full)

    def test_support(self):
        peer = dict(alternatives=["Lima","Rio"],margins=[1,-2])
        self.assertTrue(candidate.support("std","Where?","Lima",peer,""))
        self.assertFalse(candidate.support("std","Where?","Rio",peer,""))
        self.assertFalse(candidate.support("std","Is Lima correct?","Lima",peer,""))
        self.assertTrue(candidate.support("pro","Where?","Rio",peer,"Rio"))

        self.assertEqual(candidate.support("pro","Where?","Lima",peer,"Lima"),3)
        self.assertEqual(candidate.support("pro","Where?","Rio",peer,"Rio"),2)

    def test_retention_is_paired(self):
        from unittest.mock import patch
        import release933 as release
        trial = [dict(id=str(i),exact=str(int(i==0)),refused="0",trace="1",
                      category="Supported",confidence="0.95") for i in range(2)]
        swapped = [dict(r,exact=str(i)) for i,r in enumerate(trial)]
        results = {}
        with patch.dict(release.TRIAL_DECISIONS,std=release.decision_digest(trial)):
            release.trial_retention("std",trial,swapped,
                                    lambda name,detail,ok: results.update({name:ok}))
        self.assertFalse(results["trial exact"])
        self.assertFalse(results["trial high correct"])
        self.assertTrue(results["trial high precision"])

    def test_protected_confidence(self):
        peer = dict(alternatives=["Rome"],margins=[3])
        for ed in ("std","pro"):
            def report(p,agrees=False):
                return candidate.report(p,ed,"Where?","Rome",peer,"",agrees)
            self.assertEqual(report(.9),.9)
            self.assertEqual(report(.6,True),.6)
            self.assertGreater(report(.6),.6)
            self.assertLess(report(.89999),.9)


if __name__=="__main__":
    unittest.main()
