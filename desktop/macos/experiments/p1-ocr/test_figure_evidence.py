import json
from pathlib import Path
import tempfile
import unittest

import numpy as np
from PIL import Image

from figure_evidence import alternative_point, ambiguous_tail, decide, retry
from figure_gate import verify_retained
from figure_review import packet
from test_digit_evidence import evidence, observation


class FigureEvidence(unittest.TestCase):
    def setUp(self):
        self.gray = np.full((20,45),255,np.uint8)
        self.gray[:,1:16] = self.gray[:,28:44] = 0
        self.gray[16:,20:23] = 0
        self.cell = dict(box=[10,5,55,25],vision=[],supported=False)
        self.record = dict(evidence(),index=0,alternative=False,
                           whole_vision=[observation("24.07")]*4,
                           whole_optical=[[["24.07",94]],[],[],[]])

    def value(self,previous=None):
        return decide(self.cell,self.record,previous,self.gray)[0]

    def test_text_figures_need_two_clear_sides(self):
        self.gray[:,20:23] = 255
        self.assertIsNone(alternative_point(self.gray))
        self.gray[11:15,20:23] = 0
        self.assertEqual(alternative_point(self.gray),[20,23])
        self.gray[9:13,23:25] = 0
        self.assertIsNone(alternative_point(self.gray))

    def test_fragment_does_not_count_as_second_dot(self):
        self.gray[12:15,25:28] = 0
        self.assertEqual(alternative_point(self.gray),[20,23])
        self.gray[:,25:28] = 255
        self.gray[:,28:36] = 255
        self.gray[16:,29:32] = 0
        self.assertIsNone(alternative_point(self.gray))

    def test_punctuation_measured_from_ink_not_padding(self):
        self.gray[-1,:] = 255
        self.assertFalse(ambiguous_tail(self.gray,[20,23]))
        self.gray[:,:16] = self.gray[:,28:] = 0
        self.gray[13:18,20:23] = 0
        self.gray[18:,20:23] = 255
        self.assertTrue(ambiguous_tail(self.gray,[20,23]))
        self.assertIsNone(self.value())

    def test_two_whole_views_and_ocr_witness(self):
        self.assertEqual(self.value(),"24.07")
        self.record["whole_vision"][1] = []
        self.assertIsNone(self.value())
        self.record["whole_vision"][1] = observation("24.07")
        self.record["whole_optical"] = [[]]*4
        self.assertIsNone(self.value())
        self.assertEqual(self.value(evidence()),"24.07")
        self.record["vision"][0][0] = observation("29")
        self.assertIsNone(self.value(evidence()))
        self.record["vision"][0][0] = observation("24")
        self.record["optical"] = [[[],[],[]],[[],[],[]]]
        self.assertIsNone(self.value(evidence()))

    def test_never_vote_away_a_number_or_sign(self):
        for text in ["24.70","+24.07","24,07","-24.07","24.7","24.","2407"]:
            self.record["whole_vision"][3] = observation(text)
            self.assertIsNone(self.value(evidence()),text)
        self.record["whole_vision"][3] = []
        self.record["optical"][0][1] = [["29",91]]
        self.assertIsNone(self.value())

    def test_suffix_needs_aligned_original_digit_groups(self):
        self.cell.update(vision=observation("07"),dot=[20,23])
        self.assertIsNone(self.value())
        self.cell["digits"] = evidence()["optical"]
        self.assertEqual(self.value(),"24.07")
        self.cell["dot"] = [15,18]
        self.assertIsNone(self.value())

    def test_never_overwrite_or_rebind_an_observation(self):
        image = Image.new("L",(70,40),255)
        image.paste(Image.fromarray(self.gray),(10,5))
        self.assertTrue(retry(image,[self.cell],[],[self.record])[0]["supported"])
        self.assertFalse(self.cell["supported"])
        with self.assertRaises(ValueError):
            retry(image,[self.cell],[],[dict(self.record,point=[19,22])])
        with self.assertRaises(ValueError):
            retry(image,[self.cell],[],[dict(self.record,whole_optical=[])])
        known = dict(self.cell,supported=True,literal="17.1")
        self.assertEqual(retry(image,[known],[],[]),[known])
        with self.assertRaises(ValueError):
            retry(image,[known],[],[self.record])

    def test_blind_form_has_no_answer_or_ocr(self):
        image = Image.new("L",(70,40),255)
        cell = dict(self.cell,figure_line="UNVERIFIED",expected="REFERENCE")
        with tempfile.TemporaryDirectory() as tmp:
            packet(image,[cell,dict(cell,supported=True)],Path(tmp))
            form = (Path(tmp)/"transcribe.md").read_text()
            self.assertNotIn("UNVERIFIED",form)
            self.assertNotIn("REFERENCE",form)
            audit = json.loads((Path(tmp)/"observations.json").read_text())
            item, = audit["withheld"]
            self.assertEqual(item["second"],"UNVERIFIED")
            self.assertIn(item["id"]+".png",form)
            self.assertNotIn("expected",item)

    def test_same_literal_moved_to_another_box_is_not_retention(self):
        slot = dict(row=1,column=2,result="correct",cells=[self.cell])
        pair = dict(start=0,placed=True,exact=True)
        before = dict(offsets=[(0,1,2)],slots=[slot],pairs=[pair])
        verify_retained(before,before)
        moved = dict(slot,cells=[dict(self.cell,box=[11,5,55,25])])
        with self.assertRaises(ValueError):
            verify_retained(before,dict(before,slots=[moved]))
        with self.assertRaises(ValueError):
            verify_retained(before,dict(before,pairs=[dict(pair,exact=False)]))
