"""A separate degraded-print reader. Training uses random typesetting only."""

import random

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import torch
from torch import nn

from figure_styles import PROBE
from synthetic_digits import FONTS, SYMBOLS, TYPE, WEIGHTS, fit, normalize


def atlas(name):
    font = ImageFont.truetype(FONTS/name,80)
    result = {}
    for c in SYMBOLS.strip():
        tile = Image.new("L",(64,96))
        ImageDraw.Draw(tile).text((32,75),c,font=font,anchor="ms",fill=255)
        if not tile.getbbox():
            raise ValueError("Empty type sample")
        result[c] = np.asarray(tile)
    return result


def degrade(text,face,rng):
    # Simulate the *first* binary printing pass separately from the
    # sampling grid used to render an archived page at viewing resolution.
    pitch = rng.randint(37,45)
    x = 0
    page = np.zeros((96,50*len(text)+90),np.uint8)
    for c in text:
        top = rng.randint(-1,1)
        ink = page[3:92,x:x+64]
        np.maximum(ink,face[c][3-top:92-top],out=ink)
        x += (pitch if c.isdigit() else rng.randint(15,40)) + rng.randint(-1,1)
        if c in ".,":
            x += rng.randrange(19)
    page = page[:,rng.randrange(9):x+18]
    stroke = rng.randint(1,6)
    if stroke > 1:
        page = cv2.dilate(page,np.ones((stroke,stroke),np.uint8))
    h = rng.choice((9,10,10,11,11,12,12,13,14,16,19,24))
    small = cv2.resize(page,(round(page.shape[1]*h/96*rng.uniform(.9,1.1)),h),
                       interpolation=cv2.INTER_AREA)
    if rng.random() < .94:
        small = cv2.threshold(small,rng.randint(66,125),255,cv2.THRESH_BINARY)[1]
    scale = rng.uniform(1.6,3.6)
    up = cv2.resize(small,None,fx=scale,fy=scale,interpolation=cv2.INTER_NEAREST)
    if rng.random() < .8:
        up = cv2.GaussianBlur(up,(5,5),rng.uniform(.38,.95))
    return normalize(up,104)


def examples(count,seed,fonts):
    rng = random.Random(seed)
    faces = [atlas(n) for n in fonts]
    images = np.empty((count,20,104),np.uint8)
    labels = np.full((count,10),SYMBOLS.index(" "),np.int64)
    for i in range(count):
        left = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        right = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        sign = rng.choice(("",)*10+("-","+"))
        text = sign+left+rng.choice((".",)*7+(",",",",""))+right
        images[i] = degrade(text,rng.choice(faces),rng)
        labels[i,:len(text)] = [SYMBOLS.index(c) for c in text]
    return images,labels


def network():
    layers = []
    channels = 1
    for width,stride in ((24,1),(32,2),(48,1),(48,2),(64,1),(64,1)):
        layers.extend((nn.Conv2d(channels,width,3,stride=stride,padding=1,bias=False),
                       nn.BatchNorm2d(width),nn.SiLU()))
        channels = width
    return nn.Sequential(*layers,nn.Conv2d(64,48,(5,1)),nn.Flatten(),
                         nn.Linear(48*26,384),nn.SiLU(),nn.Dropout(.1),
                         nn.Linear(384,10*len(SYMBOLS)),nn.Unflatten(1,(10,len(SYMBOLS))))


def reader():
    model = network()
    model.load_state_dict(torch.load(WEIGHTS/"coarse.pt",map_location="cpu",weights_only=True))
    return model.eval()


if __name__ == "__main__":
    torch.manual_seed(317042)
    fit(network(),examples(165000,317042,TYPE),examples(2048,317043,PROBE),16,"coarse")
