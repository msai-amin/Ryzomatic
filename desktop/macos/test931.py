import sys
import unittest
from pathlib import Path
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
from evidence931 import challenge, classify, mismatch
from unittest.mock import patch


class VerificationTests(unittest.TestCase):
    def test_arms(self):
        text = "The treatment group scored 16 while the control group scored 9."
        q = "How did the control group score?"
        self.assertTrue(mismatch(q, text, "16"))
        self.assertFalse(mismatch(q, text, "9"))

    def test_units(self):
        text = "During the 6-month study participants logged 25 events."
        self.assertTrue(mismatch("How many events in the 12-month study?", text, "25"))
        self.assertFalse(mismatch("How many events in the 6-month study?", text, "25"))

    def test_place(self):
        text = "The station above the dam reported zero."
        self.assertTrue(mismatch("What did the station below the dam report?", text, "zero"))
        self.assertFalse(mismatch("What did the station above the dam report?", text, "zero"))

    def test_association(self):
        self.assertTrue(mismatch("What caused fatigue?", "Fatigue was associated with stress.", "stress"))

    def test_adaptive_reader(self):
        verifier = Mock()
        verifier.nli.return_value = {"contradiction": .72}
        verifier.secondary.return_value = {"margin": -8}
        args = (verifier,"Where is the lab?", "The lab is in Oslo.", {"margin": 1}, "Oslo")
        self.assertFalse(challenge(*args, .9, True, None))
        verifier.secondary.assert_not_called()
        self.assertTrue(challenge(*args, .2, True, None))
        verifier.secondary.assert_called_once()

    @patch("evidence931.previous")
    def test_conflict(self, prior):
        yes = dict(entailment=.95, contradiction=.02, neutral=.03)
        no = dict(entailment=.03, contradiction=.96, neutral=.01)
        prior.return_value = yes
        v = Mock()
        v.nli.side_effect = [yes, yes, no]
        result = classify(v, "Rain increases yield.", "Rain increases yield. Rain decreases yield.", {})
        self.assertEqual(result["neutral"], 1)


if __name__ == "__main__":
    unittest.main()
