import unittest

import numpy as np
from PIL import Image

from edition_recheck import transcription
from print_witness import punctuation
from source_reread import decision, registered
from test_digit_evidence import observation


class SourceInk(unittest.TestCase):
    def setUp(self):
        self.low = np.full((20,45),255,np.uint8)
        self.low[:,2:16] = self.low[:,28:42] = 0
        self.low[16:,20:24] = 0
        self.fine = np.kron(self.low,np.ones((3,3),np.uint8))

    def test_identical_low_input_only_distinguishable_with_original(self):
        self.assertEqual(punctuation(self.low,self.fine),"point")
        self.assertEqual(punctuation(self.low,self.low),"unknown")
        original = np.pad(self.fine,((0,8),(0,0)),constant_values=255)
        original[60:68,60:64] = 0
        self.assertEqual(punctuation(self.low,original),"tail")

    def test_unstable_mark_is_not_a_point(self):
        original = np.pad(self.fine,((0,8),(0,0)),constant_values=255)
        original[60:68,60:64] = 125
        self.assertEqual(punctuation(self.low,original),"unknown")

    def test_registered_footprint_required(self):
        low = Image.new("L",(100,100),255)
        fine = Image.new("L",(300,300),255)
        fine.paste(Image.fromarray(self.fine),(30,30))
        self.assertIsNotNone(registered(low,fine,[10,10,55,30],self.low))
        self.assertIsNone(registered(low,fine,[35,30,80,50],self.low))
        with self.assertRaises(ValueError):
            registered(low,low,[10,10,55,30],self.low)


class SourceReview(unittest.TestCase):
    def setUp(self):
        self.cell = dict(vision=observation("18,9"),retry=observation("18."),
                         probe="18.6",figure_agreement="18.6",whole_readings=["18.6"]*8,
                         shapes=[dict(text="6",score=.99,margin=.05,rows=[1,2,3])])
        self.fresh = dict(mark="point",vision=[observation("18.6")]*2,
                          words=[[["18.",92],["6",97]]]*2)

    def test_do_not_relabel_prior_conflicts(self):
        self.assertEqual(decision(self.cell,self.fresh),"18.6")
        self.assertEqual(self.cell["vision"],observation("18,9"))
        for t in ("-18,9","18.69","19.6","+18.6","18.6%"):
            self.assertIsNone(decision(dict(self.cell,vision=observation(t)),self.fresh))

    def test_glyph_support_requires_distinct_donors(self):
        self.cell["shapes"][0]["rows"] = [1,1,3]
        self.assertIsNone(decision(self.cell,self.fresh))

    def test_refuse_uncertain_or_opposing_readings(self):
        for mark in ("tail","unknown"):
            self.assertIsNone(decision(self.cell,dict(self.fresh,mark=mark)))
        self.fresh["words"][1] = [["18,6",99]]
        self.assertIsNone(decision(self.cell,self.fresh))
        self.fresh["words"].pop()
        with self.assertRaises(ValueError):
            decision(self.cell,self.fresh)

    def test_reference_export_never_fills_in_missing_numbers(self):
        layout = [(dict(row=i//3,column=i%3,dash=i>0),None) for i in range(66)]
        first = dict(row=0,column=0,original="partial",shape="1234.567",
                     corroborated=False,conflict=True)
        self.assertEqual(transcription([first],layout)[0],["?","-","-"])
        first["corroborated"] = True
        self.assertEqual(transcription([first],layout)[0][0],"1234.567*")
        with self.assertRaises(ValueError):
            transcription([],layout)
        with self.assertRaises(ValueError):
            transcription([first],layout[:-1])
