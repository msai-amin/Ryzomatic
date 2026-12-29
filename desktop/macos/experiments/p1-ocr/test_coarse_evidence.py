import unittest

import numpy as np
from PIL import Image

from coarse_evidence import adjudicate, orientation, replay, rotation_resolves
from edition_audit import literal, shape_readings, status
from printed_shapes import classify, patch
from test_digit_evidence import observation


class ReferenceAudit(unittest.TestCase):
    def test_disagreement_must_remain_visible(self):
        r = dict(dash=False,vision=[observation("1734.019")]*2,
                 words=[[["1734.019",95]],[["1734.079",95]]],
                 parts_vision=[observation("1734"),observation("019")],
                 parts_words=[[["1734",98]],[]],shape="1734.019",optical=None)
        self.assertIsNone(literal(r))
        self.assertEqual(status(r),"competing whole reading")
        r["words"] = [[],[]]
        self.assertEqual(status(r),"partial whole evidence")
        r["parts_words"] = [[],[["079",94]]]
        self.assertEqual(status(r),"unresolved")

    def test_excludes_both_rows_from_reference_bank(self):
        tile = np.full((32,180),255,np.uint8)
        for x in (12,32,52,72,110,130,150):
            tile[1:30,x:x+14] = 0
        tile[25:30,92:97] = 0
        r = dict(dash=False,vision=[observation("1234.567")]*2,
                 words=[[["1234.567",96]]]*2)
        results = list(shape_readings([(dict(r,row=i),tile) for i in (0,1)]))
        self.assertEqual([a["shape"] for a in results],[None,None])

    def test_registration_is_small_and_does_not_wrap(self):
        stroke = np.zeros((24,16),np.float32)
        stroke[2:17,1:4] = 255
        rival = np.fliplr(stroke)
        moved = np.roll(stroke,1,axis=1)
        hit, = classify([moved],[("2",stroke),("5",rival)])
        self.assertEqual(hit["digit"],"2")
        self.assertAlmostEqual(hit["similarity"],1,places=5)
        self.assertIsNone(classify([moved],[("2",stroke)]))


class PhysicalDigits(unittest.TestCase):
    def setUp(self):
        self.gray = np.full((20,45),255,np.uint8)
        self.gray[:,2:15] = self.gray[:,28:42] = 0
        self.gray[16:,20:23] = 0
        self.cell = dict(vision=observation("9.")+observation("9"),
                         row=5,grid=1,box=[10,5,55,25],supported=False,
                         dot=[20,23],probe="9.6",figure_line="9.6",
                         digits=[[[["9",97]]],[[["6",98]]]])
        self.record = dict(index=0,point=[20,23],box=self.cell["box"],alternative=False,
                           coarse=dict(text="9.6",minimum=.98),vision=[observation("9.6")]*6,
                           words=[[["9.6",95]]]*6)
        self.shapes = [dict(text=t,rows=[0,1,2],score=.995,margin=.07) for t in "69"]
        self.prior = [dict(line=dict(text="9.6",minimum=.98))]

    def decision(self):
        return adjudicate(self.cell,self.record,self.gray,self.prior,self.shapes)[0]

    def test_resolves_only_detached_orientation(self):
        self.assertEqual(self.decision(),"9.6")
        for t in ("9.9","9,9","9. 9","9.","-9.6","6.9"):
            self.cell["vision"] = observation(t)
            self.assertIsNone(self.decision(),t)

    def test_requires_rotation_evidence_and_independent_groups(self):
        check = lambda: rotation_resolves(self.cell,self.record,"9.6",self.shapes)
        self.assertTrue(check())
        self.shapes[1]["rows"] = [1,2]
        self.assertFalse(check())
        self.shapes[1]["rows"] = [1,2,3]
        self.shapes[0]["margin"] = .001
        self.assertFalse(check())
        self.shapes[0]["margin"] = .05
        self.cell["digits"][1] = []
        self.assertFalse(check())

    def test_target_and_adjacent_rows_never_donate(self):
        glyph = patch(self.gray[:,28:42])
        bank = [(row,str(i),glyph) for row in (4,5,6) for i in range(10)]
        self.assertIsNone(orientation(self.cell,self.gray,[20,23],bank))

    def test_one_conflict_vetoes_intact_readings(self):
        self.record["words"][5] = [["9.9",95]]
        self.assertIsNone(self.decision())
        self.record["words"].pop()
        with self.assertRaises(ValueError):
            self.decision()

    def test_coarse_consensus_still_requires_split_support(self):
        self.cell.update(vision=[],digits=None)
        self.assertIsNone(self.decision())
        self.cell.update(figure_agreement="9.6")
        self.assertEqual(self.decision(),"9.6")

    def test_replay_rejects_extra_or_displaced_records(self):
        image = Image.new("L",(80,40),255)
        image.paste(Image.fromarray(self.gray),(10,5))
        with self.assertRaises(ValueError):
            replay(image,[self.cell],[],[],[self.record])
        with self.assertRaises(ValueError):
            replay(image,[self.cell],[],[self.record],[dict(self.record,index=1)])
        prior = dict(self.cell,supported=True,literal="9.6")
        self.assertEqual(replay(image,[prior],[],[],[]),[prior])
        with self.assertRaises(ValueError):
            replay(image,[prior],[],[],[self.record])
