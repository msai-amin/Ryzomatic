import unittest

import numpy as np

from micro_digits import corroborate, retry, spaced
from paired_gate import score, split
from paired_rows import paired


def fixture():
    ink = np.zeros((230,360),np.uint8)
    for y in (10,80,150):
        ink[y:y+40,8:10] = 1
        for x in (30,150,270):
            for top in (y,y+23):
                if x == 150 or y == top:
                    ink[top:top+17,x:x+14] = 1
                    ink[top:top+17,x+20:x+34] = 1
                else:
                    for k in range(6):
                        ink[top+14:top+16,x+8*k:x+8*k+4] = 1
    return ink


def read(value):
    return [dict(text=value,confidence=1)]


class PairedRows(unittest.TestCase):
    def test_sparse_second_lines_are_not_merged_or_filled(self):
        grid = paired(fixture(),[0,120,240,360],0,230)
        self.assertEqual(len(grid),6)
        for i,y in enumerate((10,80,150)):
            self.assertTrue(all(grid[2*i]))
            self.assertEqual(grid[2*i+1],[None,[150,y+23,184,y+40],None])

    def test_missing_brace_missing_dash_or_clipped_sign(self):
        for rows,columns,value in ((slice(80,120),slice(8,10),0),
                                   (slice(103,120),slice(20,80),0),
                                   (slice(88,91),slice(128,132),1)):
            ink = fixture()
            ink[rows,columns] = value
            self.assertIsNone(paired(ink,[0,120,240,360],0,230))

    def test_measure_geometry_and_transcription_separately(self):
        paper = dict(scale=100,columns=[0,100],rows=[0,50,100],slope=0,
                     reference=["1.2","1.3"],pair_starts=[0])
        a = dict(grid=0,row=5,column=2,box=[20,10,80,25],supported=True,literal="1.2")
        b = dict(a,row=6,box=[20,60,80,75],literal="1.3")
        for cell,placed,exact in ((b,True,True),(dict(b,supported=False),True,False),
                                  (dict(b,row=7),False,False),(dict(b,grid=1),False,False),
                                  (dict(b,box=[20,45,80,75]),False,False)):
            result = score(paper,(100,100),[],[a,cell])
            self.assertEqual(result["pairs"],[dict(start=0,placed=placed,exact=exact)])
            self.assertEqual(result["blocked"],not exact)

    def test_document_disjoint_references(self):
        original,seen,fresh = split()
        self.assertEqual((len(original),len(seen),len(fresh)),(4,3,2))
        self.assertEqual(sum(len(p["pair_starts"]) for p in fresh),9)
        values = [v for p in fresh for row in p["reference"] for v in row.split()]
        self.assertEqual((len(values),values.count("-")),(212,28))


class PixelReadings(unittest.TestCase):
    def test_spacing_preserves_ink_and_ignores_outer_padding(self):
        image = np.full((20,24),255,np.uint8)
        image[4:16,1:23] = 50
        result = spaced(image)
        self.assertGreater(result.shape[1],image.shape[1])
        self.assertEqual(np.sum(255-result),np.sum(255-image))
        image[:,:13] = 255
        np.testing.assert_array_equal(spaced(image),image)

    def test_conflicts_cannot_be_outvoted(self):
        cell = dict(vision=[])
        votes = [read("6.1"),read("6.1")]
        for word in ("6.7","6,1","-6.1","61"):
            prior = dict(vision=[read(word)],digits=[])
            self.assertIsNone(corroborate(cell,votes,prior))
        prior = dict(vision=votes,digits=[[[("8",90)]],[[("1",99)]]])
        self.assertIsNone(corroborate(cell,votes,prior))

    def test_replay_rejects_replacement_and_missing_evidence(self):
        gray = np.full((20,40),255,np.uint8)
        gray[:19,3:11] = gray[:19,27:36] = gray[15:19,16:20] = 0
        cell = dict(box=[0,0,40,20],supported=False,vision=[])
        entry = dict(index=0,point=[16,20],vision=[read("6.1")]*2,value="6.1",
                     digits=[[[("6",90)],[],[]],[[("1",90)],[],[]]])
        cells,_ = retry(gray,[cell],[],[entry])
        self.assertEqual(cells[0]["literal"],"6.1")
        self.assertFalse(cell["supported"])
        conflict = dict(cell,digits=[[[("8",90)]],[[("1",90)]]])
        with self.assertRaises(ValueError):
            retry(gray,[conflict],[],[entry])
        withheld,_ = retry(gray,[conflict],[],[dict(entry,value=None)])
        self.assertFalse(withheld[0]["supported"])
        for bad in ([],[dict(entry,value="6.2")],[dict(entry,point=[16,21])]):
            with self.assertRaises(ValueError):
                retry(gray,[cell],[],bad)
        with self.assertRaises(ValueError):
            retry(gray,cells,[],[entry])
