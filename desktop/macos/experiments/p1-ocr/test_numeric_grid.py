import unittest

import numpy as np

from decimal_ocr import confirm, dot, interpreted, number, separator
from numeric_gate import score_block
from reference_gate import fiscal_context, resolve
from scientific_grid import aligned_rows, blocks, dividers, split_joined


def reading(text, confidence=1):
    return [dict(text=text, confidence=confidence)]


class PrintedNumber(unittest.TestCase):
    def test_decimal_gaps_not_digit_edits(self):
        self.assertEqual(number("0.  0270"), "0.0270")
        self.assertEqual(number(". 04"), ".04")
        for s in ("0,25", "4 5", "09.", ".3.1", "1. 0 1", "-1.5", "O.1", ". 1%"):
            self.assertIsNone(number(s))

    def test_physical_mark_required(self):
        a = np.zeros((20,30), np.uint8)
        a[4:19,11:18] = 1
        self.assertIsNone(dot(a))
        a[14:19,0:5] = 1
        self.assertEqual(dot(a), (0,5))
        a[14:19,23:28] = 1
        self.assertIsNone(dot(a))
        a[:,:] = 0
        a[9:11,2:10] = 1
        self.assertIsNone(dot(a))
        self.assertIsNone(separator(np.full_like(a,180),a))

    def test_recovery_needs_real_second_reading(self):
        for text in (", 245", "\u2022 245"):
            self.assertEqual(interpreted(reading(text),reading(".245"),(0,3)), ".245")
            for alternate in ("245", ".246", "0.245", text):
                self.assertIsNone(interpreted(reading(text),reading(alternate),(0,3)))
            self.assertIsNone(interpreted(reading(text),reading(".245"),None))
            self.assertIsNone(interpreted(reading(text),reading(".245",.6),(0,3)))
        self.assertIsNone(interpreted(reading("- 245"),reading(".245"),(0,3)))

    def test_conflicting_digit_group_is_not_a_vote(self):
        vote = [[("042", 95)]]
        self.assertTrue(confirm(".042",(0,4),[vote]))
        self.assertFalse(confirm("042",(0,4),[vote]))
        self.assertFalse(confirm(".042",None,[vote]))
        self.assertFalse(confirm(".042",(0,4),[vote+[[("0420",91)]]]))
        self.assertFalse(confirm(".042",(0,4),[[[("042",79)]]]))
        self.assertFalse(confirm("0.042",(0,4),[vote]))
        self.assertTrue(confirm("0.042",(12,16),[[[("0",90)]],vote]))


class Geometry(unittest.TestCase):
    def test_closing_does_not_create_rules_from_aligned_digits(self):
        image = np.zeros((400,420), np.uint8)
        for x in (50,120,190,260):
            image[10:390,x] = 1
        for y in range(10,375,25):
            image[y:y+19,150:155] = 1
        self.assertEqual(len(dividers(image)),4)
        block, = blocks(image)
        self.assertEqual(block[2], (50,120,190,260,330))
        self.assertEqual(block[3],4)

    def test_skew_empty_slot_and_collision(self):
        columns = [[[x,y,x+10,y+14]] for x,y in ((0,3),(16,5),(48,8))]
        columns.insert(2,[])
        row, = aligned_rows(columns)
        self.assertIsNone(row[2])
        self.assertEqual(row[3][0],48)
        columns[0].append([3,5,13,19])
        self.assertEqual(aligned_rows(columns),[])

    def test_split_only_narrow_bleed(self):
        for width in (1,8):
            ink = np.zeros((140,200),np.uint8)
            rows = [[[x,y,x+20,y+20] for x in (10,60,110,160)] for y in (10,36,62,88)]
            rows[1][3] = rows[2][3] = None
            for y in (36,62):
                ink[y:y+20,160:168] = ink[y:y+20,175:183] = 1
            ink[56:62,176:176+width] = 1
            split_joined(ink,rows,[0,50,100,150,200])
            self.assertEqual(bool(rows[1][3]),width==1)
            self.assertEqual(bool(rows[2][3]),width==1)

    def test_matching_text_in_wrong_grid_does_not_pass(self):
        paper = dict(scale=100,columns=[0,50,100],rows=[0,50],slope=0,reference=["3 3"])
        a = dict(grid=0,row=1,column=2,box=[10,10,25,25],literal="3",supported=True)
        b = dict(a,column=3,box=[65,10,80,25])
        self.assertFalse(score_block(paper,(100,100),[a,b])["blocked"])
        for bad in (dict(b,grid=1),dict(b,row=0),dict(b,column=4),dict(b,supported=False)):
            self.assertTrue(score_block(paper,(100,100),[a,bad])["blocked"])
        self.assertTrue(score_block(paper,(100,100),[a,b,b])["blocked"])
        paper["reference"] = ["3 -"]
        self.assertTrue(score_block(paper,(100,100),[a,b])["blocked"])


class ContextReview(unittest.TestCase):
    def test_repetitions_require_context(self):
        a = dict(rows=["x","y"],columns=["1","1"])
        b = dict(rows=["x","y"],columns=["2","2"])
        self.assertIsNone(resolve([a,b]))
        self.assertIsNone(resolve([a,b],row="x"))
        self.assertIs(resolve([a,b],column="2"),b)
        self.assertIsNone(resolve([a,b],row="z",column="1"))

    def test_missing_or_changed_context_blocks_external_header(self):
        record = dict(row="r",previous=["1","2","3","4"],current=["5","6","7","8"],
                      columns=["a","b"],source="filing",location="exhibit")
        pair = [dict(row="r",literal=x,reasons=["period headers missing"]) for x in ("5","6")]
        text = "Reported EPS\n1\n2\n3\n4\n9 Months\n5\n6\n7\n8\n"
        self.assertEqual(fiscal_context(dict(text=text),record,pair)["periods"],["a","b"])
        for other in (text+text, text.replace("7","9"), text.replace("1","2")):
            with self.assertRaises(ValueError):
                fiscal_context(dict(text=other),record,pair)
