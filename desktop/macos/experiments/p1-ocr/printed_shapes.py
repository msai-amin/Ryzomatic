"""Same-scan shape comparisons, with no language model or column priors."""

import cv2
import numpy as np


def patch(gray):
    return cv2.resize(255-gray,(16,24),interpolation=cv2.INTER_AREA).astype(np.float32)


def compare(query,bank):
    # Align within one pixel, padding with paper rather than wrapping ink.
    def normalize(x):
        flat = x.reshape(len(x),-1)
        return flat/np.linalg.norm(flat,axis=1,keepdims=True).clip(1)

    templates = normalize(np.stack(bank))
    padded = np.pad(np.stack(query),((0,0),(1,1),(1,1)))
    sims = []
    for y in range(3):
        for x in range(3):
            view = normalize(padded[:,y:y+24,x:x+16])
            sims.append(np.einsum("ik,jk->ij",view,templates))
    return np.maximum.reduce(sims)


def classify(glyphs,donors):
    if not glyphs or len({letter for letter,_ in donors}) < 2:
        return
    labels,bank = zip(*donors)
    scores = compare(glyphs,bank)
    result = []
    for row in scores:
        best = int(row.argmax())
        rival = max(v for c,v in zip(labels,row) if c!=labels[best])
        result.append(dict(digit=labels[best],similarity=float(row[best]),
                           gap=float(row[best]-rival)))
    return result
