import unittest

import numpy as np

from counter_audit import dispute, enclosed, separate
from lattice_review import centers, draft, rank, summarize
from print_witness import leading_dash, phase_veto, recheck_mark, weak_point


class ReferenceTopology(unittest.TestCase):
    def test_open_closed_and_unstable(self):
        tile = np.full((40,32),255,np.uint8)
        self.assertIsNone(enclosed(tile))
        tile[5:35,5:27] = 0
        tile[10:30,10:22] = 255
        self.assertIs(enclosed(tile),True)
        tile[15:18,:12] = 215
        self.assertIsNone(enclosed(tile))
        tile[15:18,:12] = 255
        tile[6:8,10:12] = 255
        self.assertIs(enclosed(tile),False)

    def test_single_glyph_only(self):
        d = dict(corroborated=True,original="partial",shape="0123.456",
                 words=["0123. 456","0123. 856"])
        self.assertEqual(dispute(d),(4,"4","8"))
        for other in ("0123.866","0123,856","-0123.856","0123.456"):
            self.assertIsNone(dispute(dict(d,words=[d["shape"],other])))
        self.assertIsNone(dispute(dict(d,corroborated=False)))
        self.assertIsNone(dispute(dict(d,original="unresolved")))

    def test_distinct_pairs_no_conflicting_shapes(self):
        donors = [(p,c,v) for p in (1,2) for c,v in (("3",False),("8",True))]
        self.assertTrue(separate(False,donors,0,"3","8"))
        self.assertFalse(separate(True,donors,0,"3","8"))
        self.assertFalse(separate(None,donors,0,"3","8"))
        self.assertFalse(separate(False,donors*2,1,"3","8"))
        self.assertFalse(separate(False,donors+[(4,"3",True)],0,"3","8"))


class ScanEvidence(unittest.TestCase):
    def setUp(self):
        self.gray = np.full((20,45),255,np.uint8)
        self.gray[:,2:16] = self.gray[:,28:42] = 0
        self.gray[16:,20:24] = 0

    def test_mark_core_and_baselines(self):
        self.assertIsNone(weak_point(self.gray))
        self.gray[-1,:16] = 90
        self.assertEqual(weak_point(self.gray),"low")
        self.gray[16:,20:24] = 90
        self.assertEqual(weak_point(self.gray),"thin")

    def test_repeated_or_malformed_frames_cannot_supply_evidence(self):
        self.assertEqual(phase_veto(self.gray,[self.gray]*9),"unknown")
        with self.assertRaises(ValueError):
            phase_veto(self.gray,[self.gray]*8)
        with self.assertRaises(ValueError):
            phase_veto(self.gray,[self.gray]*8+[self.gray[:-1]])

    def test_overhang_not_connected_stroke(self):
        page = np.kron(self.gray,np.ones((3,3),np.uint8))
        page[:7,70:85] = 0
        self.assertEqual(recheck_mark(self.gray,page),"point")
        page[:50,70:72] = 0
        self.assertEqual(recheck_mark(self.gray,page),"unknown")

    def test_leading_dash_not_a_foot_or_spot(self):
        page = np.pad(self.gray,((0,0),(9,0)),constant_values=255)
        page[11:13,1:8] = 0
        self.assertTrue(leading_dash(page))
        page[11:13,8:11] = 0
        self.assertFalse(leading_dash(page))
        page[11:13,:11] = 255
        page[18:,1:8] = 0
        self.assertFalse(leading_dash(page))

    def test_interleave_in_detector_order(self):
        page = np.pad(np.repeat(np.repeat(self.gray,3,0),3,1),((0,9),(0,0)),
                      constant_values=255)
        page[60:69,60:66] = 0
        page[:3,:3] = np.arange(246,255).reshape(3,3)
        frames = [page[y::3,x::3] for y in range(3) for x in range(3)]
        self.assertEqual(phase_veto(self.gray,frames),"tail")


class DraftOnly(unittest.TestCase):
    def test_repeated_samples_and_no_grid(self):
        line = np.array([0,1,0,0,1,0,1])[:,None]
        pitch,indices = centers(np.repeat(line,4,axis=0))
        self.assertEqual(pitch,4)
        self.assertEqual(indices,[2,6,10,14,18,22,26])
        self.assertIsNone(centers(line))
        self.assertIsNone(centers(np.zeros((20,8))))

    def test_no_invented_mark_or_tie_break(self):
        self.assertIsNone(draft(dict(probe="42,7"),[["42","7"]]*3))
        self.assertIsNone(draft(dict(probe="42.7"),[["42","7"],["48","7"],["48","7"]]))
        self.assertEqual(draft(dict(probe="42.7"),[["48","7"]]*2),"48.7")

    def test_review_priority_requires_two_full_matches(self):
        groups = [["48","7"],["48","7"],["42","7"]]
        self.assertEqual(rank("42.7","48.7",groups),"48.7")
        self.assertEqual(rank("42.7","48.7",groups[1:]),"42.7")
        for line in ("-42.7","42,7","42.9",None):
            self.assertEqual(rank(line,"48.7",groups),line)

    def test_perfect_draft_cannot_complete_verified_pair(self):
        cell = dict(box=[1,2,3,4],figure_line="12.3",supported=False)
        slot = dict(row=0,column=0,expected="12.3",cells=[cell],result="missing")
        pair = dict(start=0,placed=True,exact=False)
        report = summarize(dict(slots=[slot],pairs=[pair]),{})
        self.assertTrue(report["pairs"][0]["proposal_exact"]["ranked"])
        self.assertFalse(report["pairs"][0]["verified"])
        self.assertFalse(cell["supported"])
