import unittest
from unittest.mock import patch

import numpy as np

from mark_conflicts import arbitrate
from mark_final import final_papers
from mark_recheck import recheck
from primary_pairs import match, propose
from primary_register import CENTERS, assign, kind, literals


def reading(text,score=.99):
    return dict(text=text,scores=[score]*len(text))


class PrimaryRegistration(unittest.TestCase):
    def setUp(self):
        self.slots = []
        self.lines = []
        for i in range(2):
            for j,x in enumerate(CENTERS):
                b = 540+i*8
                leader = i==1 and j==0
                self.slots.append(dict(row=i,column=j,box=[x-19,b-6,x+19,b],
                                       kind="leader" if leader else "body"))
                if not leader:
                    self.lines.append(dict(column=j,left=x-16,right=x+16,
                                           baseline=b,value="1234.056"))

    def test_leader_requires_repeated_ink(self):
        tile = np.zeros((6,38),dtype=bool)
        with self.assertRaises(ValueError):
            kind(tile)
        tile[5,::4] = True
        self.assertEqual(kind(tile),"leader")
        tile[5,:] = True
        with self.assertRaises(ValueError):
            kind(tile)

    def test_paired_offset_requires_leader(self):
        self.lines[0]["baseline"] += 5
        self.assertEqual(assign(self.slots,self.lines)[3]["value"],"-")
        self.slots[3]["kind"] = "body"
        with self.assertRaises(ValueError):
            assign(self.slots,self.lines)

    def test_no_duplicate_missing_or_displaced_text(self):
        for lines in (self.lines[:-1],self.lines+[self.lines[0]],
                      [dict(self.lines[0],baseline=550),*self.lines[1:]],
                      [dict(self.lines[0],left=100,right=132),*self.lines[1:]]):
            with self.assertRaises(ValueError):
                assign(self.slots,lines)

    def test_accept_literal_not_embedded_substring(self):
        def parse(s):
            chars = [f'<char bbox="{166+i*3} 400 {169+i*3} 400" c="{c}"/>'
                     for i,c in enumerate(s)]
            return list(literals("<page>"+"".join(chars)+"</page>"))
        self.assertEqual(parse("1234. 056")[0]["value"],"1234.056")
        for value in ("-1234.056","1234,056","1234.0 56","1234.056x"):
            with self.assertRaises(ValueError):
                parse(value)

    def test_only_single_fraction_change(self):
        self.assertEqual(propose("1234.056","1234.058"),"1234.058")
        for old in ("1234.065","1235.058","1234,058","-1234.058","1234.58",None):
            self.assertEqual(propose(old,"1234.058"),old)

    def test_unique_cross_render_placement(self):
        s = dict(box=[153,512,191,518])
        box = (424,1392,513,1408)
        self.assertEqual(match(s,[box]),box)
        for options in ([],[box,box],[(424,1413,513,1430)]):
            with self.assertRaises(ValueError):
                match(s,options)


class MarkConflicts(unittest.TestCase):
    def test_disjoint_frozen_pages(self):
        self.assertEqual(len(final_papers()),3)

    def test_conflict_veto_never_flips_a_mark(self):
        for prior,value in (("tail","12.000"),("point","12,000")):
            self.assertEqual(arbitrate(None,prior,[reading(value)]*2),"unknown")
            self.assertEqual(arbitrate(None,prior,[reading(value,.7)]*2),prior)

    @patch("mark_recheck.inspect")
    def test_single_scale_point_with_opposing_reads(self,inspect):
        reads = [reading("12.000",.6),reading("12, 000",.7)]
        for scale,expected in (("unknown","unknown"),("point","point")):
            inspect.return_value = dict(compact="point",physical=scale)
            self.assertEqual(recheck(None,"point",reads,None),(expected,None))

    @patch("mark_conflicts.component")
    def test_faint_tail_requires_three_aligned_masks(self,component):
        a = ("tail",5,9)
        for v in (None,("tail",9,10),("point",5,9),a):
            component.side_effect = [a,a,v]
            self.assertEqual(arbitrate(None,"unknown",[reading("1,012")]*2),
                             "tail" if v==a else "unknown")

    @patch("mark_recheck.component",return_value=("tail",5,9))
    def test_retry_needs_two_strong_reads_and_no_digit_conflict(self,component):
        good = reading("1,000")
        weak = reading("1,000",.6)
        tile = np.zeros((35,60),dtype="uint8")
        for reads,extra,expected in (([weak,good],good,"tail"),([weak,weak],good,"unknown"),
                                     ([weak,good],reading("1,900"),"unknown")):
            self.assertEqual(recheck(tile,"unknown",reads,lambda _:extra)[0],expected)
