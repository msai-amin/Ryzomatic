"""Experimental seven-position reader for six-pixel printed numerals."""

import argparse
import random

import cv2
import numpy as np
import torch
from torch import nn

from figure_styles import PROBE
from synthetic_digits import TYPE, WEIGHTS, fit, glyphs


NAME = "microprint"


def model():
    return nn.Sequential(
        nn.Conv2d(1,32,3,padding=1),nn.BatchNorm2d(32),nn.ReLU(),
        nn.Conv2d(32,48,3,padding=1),nn.BatchNorm2d(48),nn.ReLU(),
        nn.Conv2d(48,64,3,stride=(2,1),padding=1),nn.BatchNorm2d(64),nn.ReLU(),
        nn.Conv2d(64,64,3,stride=(2,1),padding=1),nn.BatchNorm2d(64),nn.ReLU(),
        nn.Flatten(),nn.Linear(64*2*38,256),nn.ReLU(),nn.Dropout(.1),
        nn.Linear(256,70),nn.Unflatten(1,(7,10)))


def frame(ink):
    if ink.shape[1]!=38 or len(ink) not in (6,7):
        raise ValueError("Unexpected native sampling")
    return np.pad(ink,((7-len(ink),1),(0,0)))


def samples(count,seed,faces):
    rng = random.Random(seed)
    noise = np.random.default_rng(seed)
    images = np.empty((count,8,38),np.uint8)
    digits = noise.integers(10,size=(count,7))
    for i,row in enumerate(digits):
        atlas = glyphs(rng.choice(faces))
        canvas = np.zeros((68,304),np.uint8)
        pitch = rng.randint(30,34)
        shift = rng.randint(-6,6)
        # Fixed print layout; no target crops, prefixes or magnitudes.
        for j,d in enumerate(row):
            center = (40+j*pitch if j<4 else 202+(j-4)*pitch)
            x = center+shift+rng.randint(-2,2)-22
            region = canvas[:,x:x+44]
            np.maximum(region,atlas[d],out=region)
        x = 138+shift
        np.maximum(canvas[:,x:x+44],atlas[10],out=canvas[:,x:x+44])
        spread = rng.randint(1,5)
        canvas = cv2.dilate(canvas,np.ones((spread,spread),np.uint8))
        offset = rng.randint(1,9)
        strip = cv2.resize(canvas[offset:offset+56],(38,7),interpolation=cv2.INTER_AREA)
        threshold = rng.uniform(64,130)+noise.normal(0,rng.uniform(1,18),strip.shape)
        ink = (strip>threshold).astype(np.uint8)*255
        if not ink[-1].any():
            ink = ink[:-1]
        elif not ink[0].any():
            ink = ink[1:]
        images[i] = frame(ink)
    return images,digits


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("--train",action="store_true")
    args = cli.parse_args()
    cv2.setNumThreads(1)
    torch.set_num_threads(3)
    torch.manual_seed(7407)
    if args.train:
        fit(model(),samples(120000,7407,TYPE),samples(2048,7408,PROBE),14,NAME)
        return
    from io import BytesIO
    from PIL import Image
    from primary_register import layout, extract, SHA, OUT, digest
    from paired_gate import split
    import json

    reader = model()
    path = WEIGHTS/(NAME+".pt")
    reader.load_state_dict(torch.load(path,map_location="cpu",weights_only=True))
    reader.eval()
    page = np.asarray(Image.open(BytesIO(extract("pgmraw","-r96"))))
    slots = list(layout(page))
    inputs = np.stack([frame(255-t) for m,t in slots if m["kind"]=="body"])
    if len(inputs)!=46 or len(slots)!=66:
        raise ValueError("Incomplete grid")
    with torch.inference_mode():
        scores = reader(torch.from_numpy(inputs).float().unsqueeze(1)/255).softmax(-1)
    predictions = iter(scores.argmax(-1).tolist())
    records = [dict(m,digits="".join(map(str,next(predictions))) if m["kind"]=="body" else None)
               for m,_ in slots]
    # Reference digits enter after all predictions. No mark is assumed or scored.
    paper, = [p for p in split()[1] if p["sha256"]==SHA]
    truth = [s.replace(".","") for row in paper["reference"] for s in row.split()]
    matches = []
    correct = 0
    for r,expected in zip(records,truth,strict=True):
        if (expected=="-")!=(r["digits"] is None):
            raise ValueError("Misplaced numeric body")
        matches.append((r["digits"] or "-")==expected)
        if r["digits"]:
            correct += sum(a==b for a,b in zip(r["digits"],expected,strict=True))
    pairs = [all(matches[i:i+6]) for i in range(0,66,6)]
    print("digits",correct,"/322, complete strings",sum(matches)-20,"/46, digit pairs",sum(pairs),"/11")
    (OUT/"microprint.json").write_text(json.dumps(dict(review_only=True,source=SHA,
        weights=digest(path),records=records,pairs=pairs),indent=2)+"\n")
    if not all(pairs):
        raise SystemExit("Incomplete digit recognition")


if __name__=="__main__":
    main()
