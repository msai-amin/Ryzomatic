import sys
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
from evidence932 import challenge, classify, qualified, refine, resolve


class EvidenceTests(unittest.TestCase):
    def test_formula(self):
        source = "At high pressure N\n2 dissolves."
        self.assertTrue(challenge("When does N dissolve?", source, "high pressure"))
        self.assertFalse(challenge("When does N2 dissolve?", source, "high pressure"))

    def test_qualifiers(self):
        self.assertTrue(challenge("How many mg?", "The dose was 5 kg.", "5 kg"))
        self.assertTrue(challenge("How far below the lake?", "17 km across the lake.", "17 km"))
        self.assertTrue(challenge("What was the mean?", "The median was 21.", "21"))
        self.assertFalse(challenge("What increased?", "A increased while B decreased.", "A"))
        self.assertTrue(challenge("What increased?", "A increased while B decreased.", "B"))

    def test_modal_scope(self):
        q = "What can heat cause?"
        self.assertTrue(qualified(q, "We may have fatigue because of heat.", "fatigue"))
        self.assertFalse(qualified(q, "We may have fatigue because of stress.", "fatigue"))

    def test_science_recovery(self):
        v = Mock()
        pred = dict(span="rubber", margin=9)
        v.span.return_value = pred
        args = v, "What does cork replace?", "Cork is used instead of rubber.", pred, "rubber"
        self.assertTrue(resolve(*args, .8, pred))
        self.assertFalse(resolve(*args, .4, pred))
        v.span.return_value = dict(span="metal", margin=10)
        self.assertFalse(resolve(*args, .8, pred))

    def test_keep_locative_complement(self):
        v = Mock()
        pred = dict(span="a port in France", margin=2, alternatives=["a port in France", "a port"], margins=[2,1])
        peer = dict(span="a port", margin=1)
        v.span.return_value = peer
        self.assertIs(refine(v, "Where is the port?", "Coastal. A ship entered a port in France.",
                             pred, {"a port in France":.2, "a port":.5}, peer, False), pred)
        v.span.assert_not_called()

    def test_local_confirmation(self):
        v = Mock()
        pred = dict(span="port", margin=2, alternatives=["port", "blue port"], margins=[2,1])
        args = v, "Which port?", "Closed. The blue port opened.", pred, {"port":.3,"blue port":.4}
        peer = dict(span="blue port", margin=1)
        v.span.return_value = peer
        self.assertEqual(refine(*args, peer, True)["span"], "blue port")
        v.span.return_value = pred
        self.assertIs(refine(*args, peer, True), pred)
        v.secondary.assert_not_called()

    @patch("evidence932.prior", return_value={"entailment":1.})
    def test_statistic(self, prior):
        self.assertEqual(classify(Mock(), "The median is 2.", "The mean is 2.", {})["neutral"], 1.)


if __name__ == "__main__":
    unittest.main()
