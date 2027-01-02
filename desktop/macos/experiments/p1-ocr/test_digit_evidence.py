import unittest

import numpy as np
from PIL import Image

from binary_rows import extend, tracks
from digit_evidence import decide, evaluate, separate
from local_digits import descender, period, trace


def observation(text):
    return [dict(text=text,confidence=1)]


def evidence():
    return dict(line=dict(text="24.07",minimum=.98),
                groups=[[dict(text=t,minimum=.99)]*2 for t in ("24","07")],
                point=[20,23],box=[10,5,55,25],
                optical=[[[[t,91]],[],[]] for t in ("24","07")],
                vision=[[observation(t)]*2 for t in ("24","07")])


class DigitSupport(unittest.TestCase):
    def test_tail_extending_below_both_groups(self):
        gray = np.full((20,48),255,np.uint8)
        gray[:18,1:15] = gray[:18,35:46] = 0
        gray[15:18,18:22] = 0
        self.assertFalse(descender(gray,[18,22]))
        gray[18,19] = 120
        self.assertFalse(descender(gray,[18,22]))
        gray[18:,19] = 0
        self.assertTrue(descender(gray,[18,22]))

    def test_no_inferred_period(self):
        gray = np.full((20,48),255,np.uint8)
        gray[:19,1:15] = gray[:19,35:46] = 0
        self.assertIsNone(period(gray))
        gray[15:19,18:22] = 0
        self.assertEqual(period(gray),[18,22])
        gray[15:19,25:29] = 0
        self.assertIsNone(period(gray))
        gray[15:19,18:22] = 255
        gray[:5,25:29] = 0
        self.assertIsNone(period(gray))

    def test_spacing_only_adds_blank_pixels(self):
        group = np.arange(20*36,dtype=np.uint8).reshape(20,36)
        result = separate(group)
        self.assertGreater(result.shape[1],36)
        np.testing.assert_array_equal(result[:,(result != 255).any(axis=0)],group)

    def test_two_networks_do_not_verify_a_reading(self):
        original = dict(vision=[])
        r = evidence()
        self.assertEqual(decide(original,r),"24.07")
        r["optical"] = [[[],[],[]],[[],[],[]]]
        r["vision"] = [[[],[]],[[],[]]]
        self.assertIsNone(decide(original,r))
        r = evidence()
        r["optical"][1][2] = [["01",98]]
        self.assertIsNone(decide(original,r))
        r = evidence()
        r["groups"][1][0] = dict(text="7",minimum=.99)
        self.assertIsNone(decide(original,r))

    def test_vision_witness_requires_both_views_and_strict_scores(self):
        r = evidence()
        r["optical"] = [[[],[],[]],[[],[],[]]]
        self.assertEqual(decide(dict(vision=[]),r),"24.07")
        r["line"]["minimum"] = .91
        self.assertIsNone(decide(dict(vision=[]),r))
        r["line"]["minimum"] = .99
        r["vision"][1][0] = observation("70")
        self.assertIsNone(decide(dict(vision=[]),r))

    def test_prefix_needs_actual_clipping_and_same_separator(self):
        r = evidence()
        cell = dict(vision=observation("24"),dot=[20,23],box=[10,5,53,25],
                    local_box=r["box"],rect=[8,3,53,27])
        self.assertEqual(decide(cell,r),"24.07")
        for changed in (dict(rect=[8,3,55,27]),dict(dot=[14,17]),
                        *(dict(vision=observation(s)) for s in ("24,07","-24.07","24.7","07","23"))):
            self.assertIsNone(decide(dict(cell,**changed),r))

    def test_replay_rejects_surplus_evidence(self):
        image = Image.new("L",(200,200),255)
        with self.assertRaises(ValueError):
            evaluate(image,[],evidence=[evidence()])


class RuleRecovery(unittest.TestCase):
    def test_local_rule_requires_vertical_support(self):
        ink = np.zeros((90,120),np.uint8)
        ink[:,12:14] = ink[:,99:101] = 1
        ink[30:50,38:88] = 1
        row = [[5,30,15,50],None,[105,30,115,50]]
        self.assertEqual(trace(ink,row,10,97),[38,30,88,50])
        ink[:30,12:14] = ink[50:,12:14] = 0
        self.assertIsNone(trace(ink,row,10,97))

    def test_fragmented_rules_retain_verified_box(self):
        gray = np.full((450,340),255,np.uint8)
        for x in range(20,321,60):
            gray[30:420,x:x+2] = 0
        gray[195:211,20:322] = 255
        for y in (90,130,250,300):
            for x in range(30,300,60):
                gray[y:y+16,x:x+10] = gray[y:y+16,x+18:x+28] = 0
        self.assertEqual(len(list(tracks((gray==0).astype(np.uint8)))),1)
        known = dict(grid=2,row=0,column=1,box=[30,90,58,106],literal="6.1",supported=True)
        cells = extend(gray,[known])
        self.assertEqual(len(cells),20)
        retained, = [c for c in cells if c["supported"]]
        self.assertEqual(retained["box"],known["box"])
        self.assertEqual(retained["literal"],"6.1")
        self.assertEqual(retained["previous"],[2,0,1])
        gray[0,0] = 100
        self.assertEqual(extend(gray,[known]),[known])
