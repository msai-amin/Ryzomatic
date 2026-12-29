"""Synthetic low-pitch numeral strings, with no data from the paper."""

import random

import cv2
import numpy as np
import torch

from figure_styles import PROBE
from synthetic_digits import TYPE, WEIGHTS, classifier, fit, glyphs, normalize


def samples(count,seed,fonts):
    rng = random.Random(seed)
    images = np.empty((count,20,60),np.uint8)
    labels = np.full((count,5),10,np.int64)
    for i in range(count):
        atlas = glyphs(rng.choice(fonts))
        n = rng.randint(1,5)
        pitch = rng.randint(29,34)
        strip = np.zeros((68,pitch*(n-1)+52),np.uint8)
        dx = rng.randrange(8)
        for j in range(n):
            digit = rng.randrange(10)
            labels[i,j] = digit
            x = dx+j*pitch
            area = strip[:,x:x+44]
            np.maximum(area,atlas[digit],out=area)
        stroke = rng.randint(1,4)
        if stroke>1:
            strip = cv2.dilate(strip,np.ones((stroke,stroke),np.uint8))
        # Each character spans only a few *source* samples. Vary scan
        # phase independently of stroke width and threshold.
        strip = strip[rng.randrange(8):]
        scale = rng.uniform(3.45,5.3)/pitch
        reduced = cv2.resize(strip,None,fx=scale,fy=scale*rng.uniform(.97,1.15),
                             interpolation=cv2.INTER_AREA)
        binary = cv2.threshold(reduced,rng.randint(60,124),255,cv2.THRESH_BINARY)[1]
        images[i] = normalize(binary,60)
    return images,labels


def reader():
    net = classifier()
    net.load_state_dict(torch.load(WEIGHTS/"lattice.pt",map_location="cpu",weights_only=True))
    return net.eval()


if __name__=="__main__":
    seed = 84029
    torch.manual_seed(seed)
    fit(classifier(),samples(130000,seed,TYPE),samples(2048,seed+1,PROBE),16,"lattice")
