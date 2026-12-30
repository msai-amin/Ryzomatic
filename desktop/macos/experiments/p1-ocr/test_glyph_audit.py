import unittest

import numpy as np

from glyph_audit import corroborate, glyph
from scan_repeat import BASE, check


class GlyphAuditTests(unittest.TestCase):
    def test_clipped_and_duplicate_candidates(self):
        tile = np.full((60,180),255,np.uint8)
        tile[10:45,10:30] = tile[10:45,140:155] = 0
        tile[39:49,40:46] = 0
        patch,rect = glyph(tile)
        self.assertEqual(patch.shape,(24,20))
        self.assertEqual(rect,[40,39,6,10])
        self.assertIsNone(glyph(tile[:53]))
        tile[39:49,50:56] = 0
        self.assertIsNone(glyph(tile))

    def test_shape_cannot_authorize_or_reverse_a_literal(self):
        result = dict(best=dict(point=.99,tail=.94),
                      neighbors=[(.98,i,"point") for i in range(5)])
        self.assertEqual(corroborate(result,"point"),"point")
        for prior in ("unknown","tail"):
            self.assertEqual(corroborate(result,prior),"unknown")
        result["best"]["tail"] = .98
        self.assertEqual(corroborate(result,"point"),"unknown")
        result["best"]["tail"] = .94
        result["neighbors"][-1] = (.94,10,"tail")
        self.assertEqual(corroborate(result,"point"),"unknown")

    def test_net_improvement_cannot_hide_a_page_loss(self):
        data = []
        for i,(page,n) in enumerate(BASE.items()):
            errors = n+1 if i==0 else max(n-2,0)
            count = 148 if i else 151
            data.extend([f"TRACE {page}-restored.pdf sample",f"REOPEN {page} sample",
                         f"SCAN {page} errors {errors} of {count} output {count}"])
        self.assertEqual(check("\n".join(data))[1],{"a006":1})
