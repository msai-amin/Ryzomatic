"""Train isolated OCR probes using only typeset, uniformly random strings."""

import argparse
import random
from functools import lru_cache
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import torch
from torch import nn

from artifacts import ROOT


WEIGHTS = ROOT/"digit-probes"
FONTS = Path("/System/Library/Fonts")
TYPE = ("Times.ttc","Supplemental/Baskerville.ttc","Supplemental/Times New Roman.ttf",
        "Supplemental/Bodoni 72.ttc","Supplemental/PTSerif.ttc","Palatino.ttc",
        "Supplemental/Charter.ttc","Supplemental/Times New Roman Bold.ttf")
SYMBOLS = "0123456789.,-+ "


@lru_cache(None)
def glyphs(name):
    font = ImageFont.truetype(FONTS/name,64)
    images = []
    for char in SYMBOLS:
        canvas = Image.new("L",(44,68))
        ImageDraw.Draw(canvas).text((22,54),char,font=font,fill=255,anchor="ms")
        images.append(np.asarray(canvas))
    return images


def normalize(ink, width):
    # The box is independent of the number and width of predicted digits.
    x,y,w,h = cv2.boundingRect((ink > 110).astype(np.uint8))
    if not w or not h:
        return np.zeros((20,width),np.uint8)
    return cv2.resize(ink[y:y+h,x:x+w],(width,20),interpolation=cv2.INTER_LINEAR)


def print_scan(chars, rng, name, line=False, originals=None, sizes=None):
    atlas = glyphs(name)
    ink = np.zeros((68,44*(len(chars)+1)),np.uint8)
    x = 0
    tracking = rng.randint(-3,3)
    for char in chars:
        symbol = SYMBOLS.index(char)
        dx = rng.randint(-1,1)
        box = ink[:,x:x+44]
        np.maximum(box,atlas[symbol],out=box)
        x += (32 if symbol < 10 else rng.randint(15,25)) + tracking + dx
        if line and char in ".,":
            x += rng.randint(0,20)
    ink = ink[:,:x+16]
    spread = rng.choice((0,1,2,3,4))
    if spread:
        ink = cv2.dilate(ink,np.ones((spread+1,spread+1),np.uint8))
    # Sample ink at independent subpixel phases and scan resolutions.
    ink = ink[rng.randrange(7):,rng.randrange(6):]
    if originals is not None:
        # Preserve the actual ink before sampling, without consuming an
        # additional random draw or re-typesetting a proposed reading.
        originals.append(255-ink)
    height = rng.choice((8,9,9,10,10,11,11,12,13,15,18,25))
    width = max(5,round(height*ink.shape[1]/ink.shape[0]*rng.uniform(.88,1.09)))
    if sizes is not None:
        sizes.append((width,height))
    tiny = cv2.resize(ink,(width,height),interpolation=cv2.INTER_AREA)
    if rng.random() < .88:
        tiny = cv2.threshold(tiny,rng.randint(59,125),255,cv2.THRESH_BINARY)[1]
    if rng.random() < .45:
        tiny = cv2.resize(tiny,None,fx=3,fy=3,interpolation=cv2.INTER_NEAREST)
        tiny = cv2.GaussianBlur(tiny,(3,3),.72)
    return tiny


def examples(count,seed,fonts=TYPE):
    rng = random.Random(seed)
    inputs = np.empty((count,20,60),np.uint8)
    labels = np.full((count,5),10,np.int64)
    for i in range(count):
        digits = [rng.randrange(10) for _ in range(rng.randint(1,5))]
        text = "".join(str(n) for n in digits)
        inputs[i] = normalize(print_scan(text,rng,rng.choice(fonts)),60)
        labels[i,:len(digits)] = digits
    return inputs,labels


def lines(count,seed,fonts=TYPE):
    rng = random.Random(seed)
    inputs = np.empty((count,20,104),np.uint8)
    labels = np.full((count,10),SYMBOLS.index(" "),np.int64)
    for i in range(count):
        left = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        right = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        mark = rng.choice((".",".",".",".",".",",",""))
        sign = rng.choice(("",)*12+("-","+"))
        text = sign+left+mark+right
        inputs[i] = normalize(print_scan(text,rng,rng.choice(fonts),True),104)
        labels[i,:len(text)] = [SYMBOLS.index(c) for c in text]
    return inputs,labels


def line_reader():
    return nn.Sequential(
        nn.Conv2d(1,24,5,padding=2,stride=2),nn.BatchNorm2d(24),nn.SiLU(),
        nn.Conv2d(24,32,3,padding=1),nn.BatchNorm2d(32),nn.SiLU(),
        nn.Conv2d(32,48,3,padding=1,stride=2),nn.BatchNorm2d(48),nn.SiLU(),
        nn.Conv2d(48,64,3,padding=1),nn.BatchNorm2d(64),nn.SiLU(),
        nn.Conv2d(64,64,3,padding=1),nn.BatchNorm2d(64),nn.SiLU(),
        nn.Conv2d(64,48,(5,1)),nn.Flatten(),nn.Linear(26*48,512),
        nn.SiLU(),nn.Dropout(.1),nn.Linear(512,10*len(SYMBOLS)),
        nn.Unflatten(1,(10,len(SYMBOLS))))


def classifier():
    return nn.Sequential(
        nn.Conv2d(1,24,3,padding=1),nn.BatchNorm2d(24),nn.ReLU(),
        nn.Conv2d(24,32,3,padding=1,stride=2),nn.BatchNorm2d(32),nn.ReLU(),
        nn.Conv2d(32,48,3,padding=1),nn.BatchNorm2d(48),nn.ReLU(),
        nn.Conv2d(48,64,3,padding=1,stride=2),nn.BatchNorm2d(64),nn.ReLU(),
        nn.Conv2d(64,64,3,padding=1),nn.BatchNorm2d(64),nn.ReLU(),
        nn.Flatten(),nn.Linear(64*5*15,256),nn.ReLU(),nn.Dropout(.15),
        nn.Linear(256,55),nn.Unflatten(1,(5,11)))


def load(name):
    model = {"groups":classifier,"lines":line_reader}[name]()
    model.load_state_dict(torch.load(WEIGHTS/(name+".pt"),map_location="cpu",weights_only=True))
    return model.eval()


@torch.inference_mode()
def decode(model, crops, group=False):
    if not crops:
        return []
    width = 60 if group else 104
    batch = np.stack([normalize(255-c,width) for c in crops])
    probs = model(torch.from_numpy(batch).float().unsqueeze(1)/255).softmax(-1)
    scores,labels = probs.max(-1)
    alphabet = "0123456789 " if group else SYMBOLS
    return [dict(text="".join(alphabet[i] for i in row).rstrip(),minimum=float(score))
            for row,score in zip(labels.tolist(),scores.amin(-1).tolist(),strict=True)]


def fit(model, samples, holdout, epochs, name):
    device = "mps" if torch.backends.mps.is_available() else "cpu"
    model.to(device)
    def tensors(data):
        x,y = data
        return torch.as_tensor(x,device=device).float().unsqueeze(1)/255,torch.as_tensor(y,device=device)
    x,y = tensors(samples)
    test,truth = tensors(holdout)
    optimizer = torch.optim.AdamW(model.parameters(),lr=.002)
    schedule = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer,epochs)
    loss = nn.CrossEntropyLoss()
    WEIGHTS.mkdir(exist_ok=True)
    for epoch in range(epochs):
        model.train()
        for batch in torch.randperm(len(x),device=device).split(256):
            optimizer.zero_grad(set_to_none=True)
            pred = model(x[batch])
            cost = loss(pred.transpose(1,2),y[batch])
            cost.backward()
            optimizer.step()
        schedule.step()
        model.eval()
        with torch.no_grad():
            pred = torch.cat([model(b).argmax(-1) for b in test.split(256)])
            print(name,device,epoch+1,"synthetic exact",int((pred==truth).all(1).sum()),len(truth),flush=True)
        torch.save(model.state_dict(),WEIGHTS/(name+".pt"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("mode",choices=("groups","lines"))
    args = parser.parse_args()
    holdout = ("Supplemental/PTSerifCaption.ttc",)
    if args.mode == "groups":
        torch.manual_seed(614)
        fit(classifier(),examples(80000,614),examples(2048,615,holdout),12,"groups")
    else:
        torch.manual_seed(720)
        fit(line_reader(),lines(140000,720),lines(2048,721,holdout),18,"lines")
