import json
import math
import unittest
from unittest.mock import patch

import blend933 as blend
import fresh933


class Blend(unittest.TestCase):
    def test_fit_uses_development_only(self):
        with (patch.object(blend,"snapshots",return_value={"reference":[]}) as read,
              patch.object(blend,"select",return_value=[0.,0.])):
            self.assertEqual(blend.profile(),{"reference":[0.,0.]})
            read.assert_called_once_with("development")

    @unittest.skipUnless(blend.path("validation").exists(),"local snapshots")
    def test_post_exclusion_membership(self):
        dev,held = [blend.snapshots(name) for name in ("development","validation")]
        def groups(data):
            return {r["document"] for items in data.values() for r in items[0]}
        self.assertEqual([sum(len(x[0]) for x in data.values()) for data in (dev,held)],[456,204])
        self.assertEqual([len(groups(data)) for data in (dev,held)],[250,117])
        self.assertFalse(groups(dev) & groups(held))

    def test_bounded_weights(self):
        rows = [("doc1",False,.5,.75,0),("doc2",True,.5,.75,1)]
        self.assertEqual(blend.fit(rows,"split"),[0,1])
        self.assertEqual(blend.fit(rows[:1],"split"),[0,0])
        self.assertEqual(blend.fit(rows,"fallback"),[0,0])
        balanced = [(str(i),False,.4,.6,i%2) for i in range(10)]
        for weight in blend.fit(balanced,"pooled"):
            self.assertAlmostEqual(weight,.5)

    def test_no_decision_or_tier_change(self):
        base = dict(id="a",confidence=.69,answer="yes",exact=1,unanimous=True)
        top = dict(base,confidence=.86)
        self.assertAlmostEqual(blend.adjusted(([base],[base],[top]),[0,.5])[0]["confidence"],.775)
        self.assertEqual(base["confidence"],.69)
        for invalid in (dict(top,id="b"),dict(top,answer="no"),dict(top,exact=0),
                        dict(top,confidence=.9),dict(top,confidence=math.nan)):
            with self.assertRaises(ValueError):
                blend.pair(base,invalid)
        self.assertEqual(blend.probability([1,1],.98,.98,False),.98)
        with self.assertRaises(ValueError):
            blend.probability([0,1.01],.5,.6,True)

    def test_document_support(self):
        rows = [dict(document="one",confidence=.5,unanimous=True,exact=1)]*100
        with self.assertRaises(ValueError):
            blend.select(([],rows,[dict(r,confidence=.6) for r in rows]))
        rows = [dict(document=str(i),confidence=.6,unanimous=bool(i%2),exact=i%2)
                for i in range(30)]
        with patch("builtins.print"):
            weights = blend.select(([],rows,[dict(r,confidence=.8) for r in rows]))
        self.assertEqual(weights,[0.,1.])

    @unittest.skipUnless((blend.ROOT/"train-v2.0.json").exists(),"local sources")
    def test_disjoint(self):
        splits = fresh933.splits()
        batches = []
        for name,group in splits.items():
            rows = group["reference"]+group["narrative"]
            self.assertEqual(fresh933.digest(json.dumps(rows,sort_keys=True)),blend.MANIFEST[name])
            batches.append(rows)
        for field in (lambda r:r[0]["id"],lambda r:r[0]["question"],lambda r:r[1],lambda r:r[2]):
            a,b = [{fresh933.data.key(field(r)) for r in batch} for batch in batches]
            self.assertFalse(a & b)
