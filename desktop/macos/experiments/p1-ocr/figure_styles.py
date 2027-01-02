"""Additional readers for text figures and coarse lining figures. No page inputs."""

import argparse
import random

import cv2
import numpy as np
import torch

from synthetic_digits import (SYMBOLS, TYPE, WEIGHTS, classifier, fit, glyphs,
                              line_reader, normalize, print_scan)


TEXT_FACES = tuple("Supplemental/"+s for s in (
    "Bodoni 72 OS.ttc","Georgia.ttf","BigCaslon.ttf","Hoefler Text.ttc","Didot.ttc"))
TRAIN = TYPE+TEXT_FACES+("Supplemental/Iowan Old Style.ttc","Supplemental/Arial.ttf")
PROBE = ("Supplemental/Georgia Bold.ttf","Supplemental/PTSerifCaption.ttc")


def samples(count,seed,whole,faces):
    for face in faces:
        if not all(g.any() for c,g in zip(SYMBOLS,glyphs(face),strict=True) if c != " "):
            raise ValueError("Unrendered synthetic symbol: "+face)
    rng = random.Random(seed)
    width = 104 if whole else 60
    alphabet = SYMBOLS if whole else "0123456789 "
    images = np.empty((count,20,width),np.uint8)
    labels = np.full((count,10 if whole else 5),alphabet.index(" "),np.int64)
    for i in range(count):
        face = rng.choice(faces)
        size = rng.randint(1,4 if whole else 5)
        text = "".join(str(rng.randrange(10)) for _ in range(size))
        if whole:
            sign = rng.choice(("",)*10+("-","+"))
            punctuation = rng.choice((".",)*6+(",",",",""))
            fraction = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
            text = sign+text+punctuation+fraction
        ink = print_scan(text,rng,face,whole)
        # Reproduce nonintegral page enlargement and subsequent resampling
        # without teaching a reading from any measured document.
        if rng.random() < .65:
            scale = rng.uniform(1.7,3.3)
            ink = cv2.resize(ink,None,fx=scale,fy=scale,interpolation=cv2.INTER_LINEAR)
            if rng.random() < .5:
                ink = cv2.GaussianBlur(ink,(3,3),.7)
        images[i] = normalize(ink,width)
        labels[i,:len(text)] = [alphabet.index(c) for c in text]
    return images,labels


def reader(whole):
    name = "figure-lines" if whole else "figure-groups"
    model = line_reader() if whole else classifier()
    model.load_state_dict(torch.load(WEIGHTS/(name+".pt"),map_location="cpu",weights_only=True))
    return model.eval()


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("mode",choices=("groups","lines"))
    whole = cli.parse_args().mode == "lines"
    seed = 46283 if whole else 84311
    torch.manual_seed(seed)
    model = line_reader() if whole else classifier()
    train = samples(160000 if whole else 100000,seed,whole,TRAIN)
    test = samples(2048,seed+1,whole,PROBE)
    fit(model,train,test,18 if whole else 14,"figure-lines" if whole else "figure-groups")
