import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import checkpoint933 as gate


class Checkpoint(unittest.TestCase):
    def test_added_or_replaced_model_requires_checkpoint(self):
        with tempfile.TemporaryDirectory() as path:
            root = Path(path)
            (root/"Verifier").mkdir()
            with patch.object(gate, "digest", side_effect=[gate.READERS["pro"],gate.READERS["std"],
                    gate.NLI,gate.RANKER,gate.SCIENCE]*2):
                self.assertTrue(gate.unchanged(root,"pro"))
                (root/"Verifier/new.onnx").touch()
                self.assertFalse(gate.unchanged(root,"pro"))
            with patch.object(gate,"digest",return_value="changed"):
                self.assertFalse(gate.unchanged(root,"pro"))
            with self.assertRaises(FileNotFoundError):
                gate.unchanged(root,"pro")

    def test_pairing_and_retention(self):
        rows = [dict(id=str(i),missing=str(int(i>=1500)),prior_agreement="0",
                     exact=str(int(i<1200)),refused=str(int(i>=1400)),
                     trace=str(int(i<1400))) for i in range(3000)]
        candidate = [r.copy() for r in rows]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertTrue(gate.compare("std",rows,candidate))
            candidate[5]["exact"],candidate[1200]["exact"] = "0","1"
            self.assertFalse(gate.compare("std",rows,candidate))
            candidate[5]["id"] = "other"
            with self.assertRaises(ValueError):
                gate.compare("std",rows,candidate)
            with self.assertRaises(ValueError):
                gate.compare("std",rows,[])


if __name__ == "__main__":
    unittest.main()
