import sys
import unittest
from unittest.mock import Mock, patch
from pathlib import Path
import subprocess

sys.path.insert(0,str(Path(__file__).resolve().parent))
from evidence933 import premise, refine, classify, incomplete_number, insufficient


class Strict30(unittest.TestCase):
    def test_numeric_fragment(self):
        for value in ["3.14", "3,000", "13", "3rd"]:
            self.assertTrue(incomplete_number(value,"3"))
        self.assertFalse(incomplete_number("Trials: 3.","3"))

    def test_uncertain_relation(self):
        v = Mock()
        peer = dict(span="a station",margin=-2)
        args = "The report mentions Oslo.", "Oslo", peer, {"entailment":.1}
        self.assertTrue(insufficient(v,"Where was the trial run?",*args))
        self.assertTrue(insufficient(v,"What triggered the incident?",*args))
        self.assertFalse(insufficient(v,"What city was named?",*args))
        self.assertFalse(insufficient(v,"Where was the trial run?",*args[:-1],{"entailment":.9}))

    def test_direction(self):
        self.assertTrue(premise("When did Ada hire Bob before 1998?", "Ada hired Bob after 1998.", "Ada"))
        self.assertFalse(premise("What did Ada do after 1998?", "She studied before 1998, but then retired.", "retired"))
        self.assertTrue(premise("Which city is east of Lima?", "A is west of Lima.", "A"))

    def test_consensus(self):
        self.assertTrue(premise("When Alice replaced Ben?", "Ben replaced Alice in May.", "May"))
        self.assertTrue(premise("What benefit for patients?", "Benefits in mice only.", "Benefits"))
        self.assertTrue(premise("When did A-127 start?", "A-125 started in May.", "May"))

    def test_protect_answer(self):
        pred = dict(span="plan and combine the statistics", margin=3)
        self.assertIs(refine(Mock(),"What?",pred["span"],pred, {pred["span"]:1},None,pred["span"]), pred)

    def test_statistics(self):
        self.assertEqual(classify(Mock(),"Clinically significant effect","Statistically significant effect",{})["neutral"],1)

    @patch("evidence933.prior")
    def test_conjunction(self, prior):
        prior.side_effect = [dict(entailment=.91,neutral=.06,contradiction=.03),
                             dict(entailment=.02,neutral=.96,contradiction=.02)]
        self.assertEqual(classify(Mock(),"A rose sharply; B rose slowly","A rose sharply.",{})["neutral"],1)


if __name__ == "__main__":
    if "--probes" in sys.argv:
        sys.argv.remove("--probes")
        root = Path(".build/933")
        with (root/"probes.log").open("w") as log:
            for _ in range(3):
                subprocess.run([root/"probe",root/".build/927/PaperLibrary"],stdout=log,check=True)
    unittest.main()
