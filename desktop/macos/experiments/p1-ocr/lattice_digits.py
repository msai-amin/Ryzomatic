"""Synthetic low-pitch numeral strings, with no data from the paper."""

import argparse
import random

import cv2
import numpy as np
import torch

from figure_styles import PROBE
from synthetic_digits import TYPE, WEIGHTS, classifier, fit, glyphs, normalize


def rough_scan(strip,pitch,rng):
    # Simulate tilted baselines and local changes in ink pressure before
    # sampling. A uniform threshold cannot reproduce broken and fused
    # strokes in the same word.
    h,w = strip.shape
    matrix = cv2.getRotationMatrix2D((w/2,h/2),rng.uniform(-3,3),1)
    paper = cv2.warpAffine(strip,matrix,(w,h))
    paper = cv2.GaussianBlur(paper,(5,5),rng.uniform(.3,1.7))
    scale = rng.uniform(3.65,4.65)/pitch
    raster = cv2.resize(paper,None,fx=scale,fy=rng.uniform(.125,.158),
                        interpolation=cv2.INTER_AREA)
    noise = np.random.default_rng(rng.getrandbits(32))
    cut = rng.uniform(63,122)+noise.normal(0,rng.uniform(5,27),raster.shape)
    return (raster>np.clip(cut,30,180)).astype(np.uint8)*255


def samples(count,seed,fonts,rough=False):
    rng = random.Random(seed)
    images = np.empty((count,20,60),np.uint8)
    labels = np.full((count,5),10,np.int64)
    for i in range(count):
        atlas = glyphs(rng.choice(fonts))
        n = rng.choice((2,3,3,4,4,5)) if rough else rng.randint(1,5)
        pitch = rng.randint(29,34)
        strip = np.zeros((68,pitch*(n-1)+52),np.uint8)
        dx = rng.randrange(8)
        for j in range(n):
            digit = rng.randrange(10)
            labels[i,j] = digit
            x = dx+j*pitch
            area = strip[:,x:x+44]
            glyph = atlas[digit]
            if rough:
                glyph = np.roll(glyph,rng.randint(-1,1),axis=0)
            np.maximum(area,glyph,out=area)
        stroke = rng.randint(1,4)
        if stroke>1:
            strip = cv2.dilate(strip,np.ones((stroke,stroke),np.uint8))
        # Each character spans only a few *source* samples. Vary scan
        # phase independently of stroke width and threshold.
        strip = strip[rng.randrange(8):]
        if rough:
            images[i] = normalize(rough_scan(strip,pitch,rng),60)
            continue
        scale = rng.uniform(3.45,5.3)/pitch
        reduced = cv2.resize(strip,None,fx=scale,fy=scale*rng.uniform(.97,1.15),
                             interpolation=cv2.INTER_AREA)
        binary = cv2.threshold(reduced,rng.randint(60,124),255,cv2.THRESH_BINARY)[1]
        images[i] = normalize(binary,60)
    return images,labels


def reader(rough=False):
    net = classifier()
    path = WEIGHTS/("rough.pt" if rough else "lattice.pt")
    net.load_state_dict(torch.load(path,map_location="cpu",weights_only=True))
    return net.eval()


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--rough",action="store_true")
    rough = cli.parse_args().rough
    seed = 429061 if rough else 84029
    torch.manual_seed(seed)
    cv2.setNumThreads(1)
    fit(classifier(),samples(160000 if rough else 130000,seed,TYPE,rough),
        samples(2048,seed+1,PROBE,rough),16,"rough" if rough else "lattice")
