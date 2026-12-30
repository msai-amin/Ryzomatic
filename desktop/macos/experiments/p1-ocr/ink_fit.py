"""Compare single-digit alternatives to a binary strip, for draft review only."""

import cv2
import numpy as np


def atlases():
    from synthetic_digits import TYPE, glyphs
    fonts = []
    for face in TYPE:
        images = np.stack(glyphs(face)[:10])
        y,x = np.nonzero(images.max(0)>110)
        fonts.append((images,(x.max()+x.min())/2,(y.max()+y.min())/2,y.max()-y.min()+1))
    return fonts


def sample(fonts,w,h,rng):
    images,cx,cy,height = fonts[rng.integers(len(fonts))]
    pitch = rng.uniform(3.6,4.35)
    sy = rng.uniform(5.6,6.65)/height
    sx = pitch/rng.uniform(29,34)
    center = rng.uniform(-1.8,1.8)+(w-1)/2
    baseline = rng.uniform(-.9,.9)+(h-1)/2
    slope = rng.uniform(-.048,.048)
    stroke = int(rng.integers(1,5))
    threshold = rng.uniform(.24,.52)
    pixels = cv2.dilate(images.transpose(1,2,0),np.ones((stroke,stroke),np.uint8))
    # Render all ten possible digits at each of the three positions in
    # one layout. Area integration precedes the simulated scanner cutoff.
    output = []
    for j in range(3):
        x = center+(j-1)*pitch
        y = baseline+slope*(x-center)
        matrix = np.array([[sx*5,0,(x-sx*cx+.4)*5],[0,sy*5,(y-sy*cy+.4)*5]])
        high = cv2.warpAffine(pixels,matrix,(5*w,5*h),flags=cv2.INTER_LINEAR)
        output.append(cv2.resize(high,(w,h),interpolation=cv2.INTER_AREA).reshape(-1,10).T)
    return np.stack(output).astype(np.float32)/255,threshold


def alternatives(text):
    if len(text)!=3 or not text.isascii() or not text.isdigit():
        raise ValueError("Expected exactly three digits")
    return [text]+[text[:j]+c+text[j+1:] for j in range(3)
                   for c in "0123456789" if c!=text[j]]


def compare(fonts,group,text,seed,n):
    # Penalize candidates with extra ink just outside the measured strip.
    ink = np.pad(group<150,1)
    h,w = ink.shape
    observed = ink.ravel().astype(np.float32)
    options = alternatives(text)
    labels = np.array([list(t) for t in options],dtype=int)
    best = np.full(len(options),np.inf)
    mass = np.zeros(len(options))
    rng = np.random.default_rng(seed)
    for _ in range(n):
        glyphs,cut = sample(fonts,w,h,rng)
        union = sum(glyphs[j,labels[:,j]] for j in range(3))
        cost = (cut-union)*8
        # A bit on the wrong side of the threshold incurs its distance
        # from that threshold. These scores are not calibrated probabilities.
        error = np.maximum(-cost,0).sum(1)+cost@observed
        np.minimum(best,error,out=best)
        mass += np.exp(-error)
    winner = int(np.argmax(mass))
    return dict(seed=seed,trials=n,closest=options[int(np.argmin(best))],
                pooled=options[winner],ratio=float(mass[winner]/max(1e-30,mass[0])))


def uncertain(groups):
    if len(groups)!=4 or any(len(g)!=3 or not g.isdigit() for g in groups):
        return set()
    return {i for i,digits in enumerate(zip(*groups,strict=True)) if len(set(digits))>=3}


def select(text,groups,runs):
    if len({r["seed"] for r in runs})<2:
        return
    candidate = runs[0]["pooled"]
    if any(r["closest"]!=candidate or r["pooled"]!=candidate
           or not np.isfinite(r["ratio"]) or r["ratio"]<4 for r in runs):
        return
    changed = [i for i,(a,b) in enumerate(zip(text,candidate,strict=True)) if a!=b]
    if len(changed)==1 and changed[0] in uncertain(groups):
        return candidate
