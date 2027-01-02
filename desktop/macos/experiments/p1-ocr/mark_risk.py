"""Learn when downsampling makes a period and comma hard to distinguish."""

import random

import cv2
import numpy as np
import torch
from torch import nn

from figure_styles import TRAIN
from synthetic_digits import WEIGHTS, print_scan


FACES = TRAIN+tuple("Supplemental/"+f for f in (
    "Arial Narrow Bold.ttf","Arial Bold.ttf","Tahoma.ttf","Tahoma Bold.ttf",
    "Andale Mono.ttf","Arial Rounded Bold.ttf","Arial Narrow.ttf","Arial Black.ttf"))


def window(gray,point):
    # Retain the projected scale of the mark relative to the neighboring
    # digit heights and the bottom edge, not the text or location.
    h,w = gray.shape
    x = round(sum(point)/2)
    pad = np.pad(255-gray,((0,0),(h,h)))
    return cv2.resize(pad[:,x:x+2*h],(40,20),interpolation=cv2.INTER_LINEAR)


def samples(n,seed):
    rng = random.Random(seed)
    images = np.zeros((n,20,40),np.uint8)
    labels = np.empty(n,np.int64)
    for i in range(n):
        face = rng.choice(FACES)
        left = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        right = "".join(str(rng.randrange(10)) for _ in range(rng.randint(1,4)))
        state = rng.getstate()
        ink = print_scan(left+"."+right,rng,face,True)
        rng.setstate(state)
        other = print_scan(left+","+right,rng,face,True)
        # Use the character pitch only to localize synthetic training
        # patches. The inference crop comes from the measured component.
        comma = rng.randrange(2)
        target = other if comma else ink
        x,y,w,h = cv2.boundingRect((target>110).astype(np.uint8))
        if not h:
            raise ValueError("Empty rendering")
        roi = target[y:y+h,x:x+w]
        center = round(w*(len(left)+.15)/(len(left)+len(right)+.85))
        # Select a low, isolated mark closest to the estimated gap.
        stats = cv2.connectedComponentsWithStats((roi>110).astype(np.uint8))[2][1:]
        marks = [a+dx/2 for a,b,dx,dy,npx in stats if b>=h*.42 and dy<=h*.5]
        location = min(marks,key=lambda a:abs(a-center)) if marks else center
        low = cv2.resize(roi,(round(20*w/h),20),interpolation=cv2.INTER_LINEAR)
        pos = round(location*low.shape[1]/w)
        images[i] = window(255-low,(pos,pos))
        labels[i] = 2 if np.array_equal(ink>110,other>110) else comma
    return images,labels


def network():
    layers = []
    channels = 1
    for width,stride in ((16,1),(24,2),(32,1),(40,2),(48,1)):
        layers.extend((nn.Conv2d(channels,width,3,stride,padding=1,bias=False),
                       nn.BatchNorm2d(width),nn.SiLU()))
        channels = width
    return nn.Sequential(*layers,nn.Flatten(),nn.Linear(48*5*10,96),nn.SiLU(),
                         nn.Dropout(.15),nn.Linear(96,3))


def load():
    model = network()
    model.load_state_dict(torch.load(WEIGHTS/"mark-risk.pt",map_location="cpu",weights_only=True))
    return model.eval()


@torch.inference_mode()
def score(model,windows):
    if not windows:
        return []
    data = torch.from_numpy(np.stack(windows)).float().unsqueeze(1)/255
    return model(data).softmax(-1).tolist()


if __name__=="__main__":
    seed = 639154
    torch.manual_seed(seed)
    device = "mps" if torch.backends.mps.is_available() else "cpu"
    net = network().to(device)
    images,labels = samples(90000,seed)
    x = torch.as_tensor(images,device=device).float().unsqueeze(1)/255
    y = torch.as_tensor(labels,device=device)
    optimizer = torch.optim.AdamW(net.parameters(),lr=.002)
    schedule = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer,12)
    for epoch in range(12):
        for batch in torch.randperm(len(x),device=device).split(256):
            optimizer.zero_grad(set_to_none=True)
            loss = nn.functional.cross_entropy(net(x[batch]),y[batch])
            loss.backward()
            optimizer.step()
        schedule.step()
        print(epoch+1,device,flush=True)
    torch.save(net.state_dict(),WEIGHTS/"mark-risk.pt")
