import unittest

import numpy as np

from restore_gate import compare, documents, shadow
from scan_restore import flatten, proposal, raw_point, replay


def reading(value, confidence=1):
    return [dict(text=value, confidence=confidence)]


def sample():
    gray = np.full((20,40),255,np.uint8)
    gray[:19,3:11] = 0
    gray[:19,27:36] = 0
    gray[15:19,16:20] = 0
    return gray


class Restoration(unittest.TestCase):
    def test_fade_is_a_separate_control(self):
        page = np.full((280,450),255,np.uint8)
        for x in (10,90,210,355):
            page[10:260,x:x+5] = 0
        faded = shadow(page)
        self.assertLess(int(faded[0,90])-int(faded[150,90]),50)
        restored = flatten(faded)
        self.assertEqual(restored.shape,page.shape)
        for x in (10,90,210,355):
            self.assertLess(restored[150,x+2],25)
            self.assertGreater(restored[150,x+13],245)
        self.assertIsNone(flatten(shadow(np.full_like(page,255))))

    def test_only_stable_baseline_component(self):
        gray = sample()
        self.assertEqual(raw_point(gray),(16,20))
        # Diagonal contact, then a real bridge to the prefix.
        gray[14,10:16] = 0
        self.assertEqual(raw_point(gray),(16,20))
        gray[15,10:16] = 0
        self.assertIsNone(raw_point(gray))
        for shade in (255,115):
            gray = sample()
            gray[15:19,16:20] = shade
            self.assertIsNone(raw_point(gray))

    def test_reject_competing_marks_and_high_specks(self):
        gray = sample()
        gray[15:19,22:25] = 0
        self.assertIsNone(raw_point(gray))
        gray = sample()
        gray[15:19,16:20] = 255
        gray[6:10,16:20] = 0
        self.assertIsNone(raw_point(gray))
        gray = sample()
        gray[:,:11] = 255
        self.assertIsNone(raw_point(gray))

    def test_full_readings_and_original_veto(self):
        a = reading("2.4")
        self.assertEqual(proposal(dict(vision=reading("2.")),[a,a]),"2.4")
        for conflict in ("2,4","-2.4","+2.4","24","2.4%","2.5","1.","2.40","2 4"):
            self.assertIsNone(proposal(dict(vision=[],retry=reading(conflict)),[a,a]))
        for other in (reading("2.4",.7),reading("2.5"),reading("24"),[]):
            self.assertIsNone(proposal(dict(vision=[]),[a,other]))

    def test_replay_cannot_override_or_invent(self):
        cell = dict(box=[0,0,40,20],supported=False,vision=[],literal=None)
        trial = dict(cells=[cell])
        digits = [[[("2",93)],[],[]],[[("4",91)],[],[]]]
        vote = dict(index=0,point=[16,20],vision=[reading("2.4")]*2,digits=digits,value="2.4")
        self.assertEqual(replay(sample(),trial,[vote])[0]["literal"],"2.4")
        self.assertFalse(cell["supported"])
        for bad in ([], [dict(vote,point=[17,21])], [dict(vote,index=1)],
                    [dict(vote,value="24")], [dict(vote,digits=digits[:1])], [vote,vote]):
            with self.assertRaises(ValueError):
                replay(sample(),trial,bad)
        digits[0][1] = [("7",85)]
        with self.assertRaises(ValueError):
            replay(sample(),trial,[vote])
        cell.update(supported=True,literal="8.4")
        self.assertEqual(replay(sample(),trial,[]),[cell])
        with self.assertRaises(ValueError):
            replay(sample(),trial,[vote])

    def test_no_netting_losses_or_unlabeled_hits(self):
        paper = dict(scale=100,columns=[0,25,50,75,100],rows=[0,50],
                     slope=0,reference=["1.1 2.2 - ?"])
        cells = [dict(grid=0,row=0,column=i,box=[25*i+2,10,25*i+18,30],supported=True,literal=v)
                 for i,v in enumerate(("1.1","2.2","3.3","4.4"))]
        result = compare(paper,(100,100),cells[:1],cells[1:])
        self.assertEqual(result["lost"],[0])
        self.assertEqual(result["gained"],[1])
        self.assertEqual(result["unverifiable"],[2,3])
        self.assertTrue(result["blocked"])

    def test_frozen_document_split(self):
        controls,fresh = documents()
        self.assertEqual((len(controls),len(fresh)),(4,3))
        values = [v for p in fresh for r in p["reference"] for v in r.split()]
        self.assertEqual((values.count("-"),len(values)),(45,225))
