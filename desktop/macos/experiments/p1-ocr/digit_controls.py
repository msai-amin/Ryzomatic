"""Unseen-typeface controls for the isolated recognizer, not document evidence."""

import json
import random
from collections import Counter

import cv2
import numpy as np
import torch
from PIL import Image

from digit_evidence import evaluate
from synthetic_digits import SYMBOLS, WEIGHTS, glyphs, load, print_scan


FONTS = ("Supplemental/Athelas.ttc","Supplemental/Cochin.ttc")


def examples(font,seed,collisions=None,originals=None,sizes=None):
    rng = random.Random(seed)
    if any(not image.any() for char,image in zip(SYMBOLS,glyphs(font)) if char != " "):
        raise ValueError("Missing control glyph")
    for index in range(32):
        left = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        right = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        value = left+"."+right
        for kind,text in (("decimal",value),("integer",left+right),("comma",left+","+right),
                          ("minus","-"+value),("plus","+"+value)):
            state = rng.getstate()
            ink = print_scan(text,rng,font,True,originals,sizes)
            if kind=="comma" and collisions is not None:
                # Audit only. Never remove these negatives, even when
                # the original printing process erased the entire tail.
                alternate = random.Random()
                alternate.setstate(state)
                if np.array_equal(ink,print_scan(value,alternate,font,True)):
                    collisions.append(index)
            if text.startswith(("-","+")):
                # A space consumes the same advance and random phases as
                # the sign. Distinguish erased signs from OCR omissions.
                blank = random.Random()
                blank.setstate(state)
                unsigned = print_scan(" "+text[1:],blank,font,True)
                if np.array_equal(ink > 110,unsigned > 110):
                    kind = "erased"
            x,y,w,h = cv2.boundingRect((ink > 110).astype(np.uint8))
            if not h:
                raise ValueError("Empty control")
            sample = cv2.resize(ink[y:y+h,x:x+w],(round(20*w/h),20),interpolation=cv2.INTER_LINEAR)
            yield kind,text,255-sample


def contact_sheet(samples):
    sheet = np.full((len(samples)*36,256),255,np.uint8)
    cells = []
    for i,(_,_,sample) in enumerate(samples):
        y = i*36+8
        w = sample.shape[1]
        sheet[y:y+20,10:10+w] = sample
        cells.append(dict(grid=0,row=i,column=0,box=[10,y,10+w,y+20],
                          supported=False,vision=[],literal=None))
    return Image.fromarray(sheet),cells


def check(font,readers,seed):
    samples = list(examples(font,seed))
    outputs,records = evaluate(*contact_sheet(samples),readers=readers)
    counts = Counter()
    for (kind,text,_),cell in zip(samples,outputs,strict=True):
        state = "withheld"
        if cell["supported"]:
            state = "correct" if kind=="decimal" and text==cell["literal"] else "wrong"
        counts[kind+"_"+state] += 1
    print(font,seed,counts,flush=True)
    return dict(font=font,seed=seed,counts=counts,records=records)


if __name__ == "__main__":
    torch.set_num_threads(3)
    readers = {key:load(key) for key in ("groups","lines")}
    reports = [check(font,readers,seed) for seed in (12037,95312) for font in FONTS]
    (WEIGHTS/"type-controls.json").write_text(json.dumps(dict(
        reports=reports,review_only=True),allow_nan=False)+"\n")
    if any(any(k.endswith("_wrong") for k in r["counts"]) or not r["counts"]["decimal_correct"]
           for r in reports):
        raise SystemExit("Unsafe or vacuous optical control")
