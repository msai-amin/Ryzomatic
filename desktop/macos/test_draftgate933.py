import math
from pathlib import Path
import unittest
from unittest.mock import patch

import constituent933
import draftgate933
import fallback933
import holdout933
import reference933
import transfer933


class DraftGate(unittest.TestCase):
    def setUp(self):
        self.reader = {"span":"north shore","margin":4}

    def score(self,module,p,draft,peer=None):
        return module.rescore(p,"north shore","north shore",self.reader,peer or self.reader,draft)

    def test_missing_vote(self):
        self.assertGreater(self.score(constituent933,.4,""),.4)
        for module in (draftgate933,fallback933):
            for draft in (None,"","...","  "):
                self.assertEqual(self.score(module,.4,draft),.4)

    def test_tiers(self):
        for p in (0,.35,.81,math.nextafter(.9,0),.9,.95,1):
            new = self.score(draftgate933,p,"north shore")
            self.assertEqual(p>=.9,new>=.9)
            if p>=.9:
                self.assertEqual(new,p)
        self.assertGreater(self.score(draftgate933,.81,"north shore"),.81)

    def test_partial_words_or_weak_peer(self):
        for peer in (dict(self.reader,span="north shoreline"),dict(self.reader,margin=0)):
            self.assertEqual(self.score(draftgate933,.72,"north shore",peer),
                             self.score(fallback933,.72,"north shore",peer))
        self.assertFalse(draftgate933.nested("","shore"))
        self.assertTrue(draftgate933.nested("shore","north shore"))

    def test_narrative_requires_disabled_generator(self):
        with self.assertRaises(ValueError):
            holdout933.evaluate([],drafts={},narrative=True)

    def test_checkpoint_remembers_one_failed_batch(self):
        with (patch.object(draftgate933,"run",return_value=True),
              patch.object(draftgate933,"counts",return_value=draftgate933.AGREEMENT),
              patch.object(constituent933,"rates",return_value=constituent933.RATES),
              patch.object(reference933,"frozen",return_value=([],{})),
              patch.object(reference933,"sample",return_value=[]),
              patch("disjoint933.sample",return_value=[]),
              patch.object(holdout933,"evaluate",side_effect=[True,False]+[True]*9) as evaluate,
              patch("builtins.print")):
            self.assertFalse(reference933.checkpoint())
            self.assertEqual(evaluate.call_count,11)

    @unittest.skipUnless(reference933.cache(5).exists(),"local drafts")
    def test_frozen_drafts(self):
        self.assertEqual([len(reference933.frozen(i)[1]) for i in range(6)],
                         [64,128,208,200,200,142])

    @unittest.skipUnless(Path(".build/933/duorc-dev.json").exists(),"local documents")
    def test_reserved_documents(self):
        key = transfer933.data.key
        held = list(reference933.sample(5))
        previous = transfer933.cases("long")
        self.assertEqual(len(held),142)
        self.assertEqual(len({key(t) for _,_,t in held}),101)
        for field in (lambda r:key(r[2]),lambda r:r[0]["id"],lambda r:key(r[0]["question"]),
                      lambda r:key(r[1])):
            self.assertTrue(set(map(field,held)).isdisjoint(map(field,previous)))
