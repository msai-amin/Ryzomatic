"""Compare digit drafts only; never authorize literals or table indexing."""

from io import BytesIO
from PIL import Image
import json
import numpy as np
from paired_refine import probe
from paired_witness import observations
from primary_challenge import propose, atlases
from primary_pairs import match
from third_reader import collect
from primary_register import layout,extract,SHA,OUT,digest
from paired_gate import split


def predict(module,inputs):
    import torch
    import microprint
    path = microprint.WEIGHTS/(module.NAME+".pt")
    net = module.model()
    net.load_state_dict(torch.load(path,map_location="cpu",weights_only=True))
    net.eval()
    with torch.inference_mode():
        scores = net(torch.from_numpy(inputs).float().unsqueeze(1)/255).softmax(-1)
    return scores.numpy(),digest(path)


def inputs():
    import microprint
    page = np.asarray(Image.open(BytesIO(extract("pgmraw","-r96"))))
    slots = list(layout(page))
    rows = [(i,s,microprint.frame(255-t)) for i,(s,t) in enumerate(slots) if s["kind"]=="body"]
    if len(rows)!=46 or len(slots)!=66:
        raise ValueError("Incomplete grid")
    return rows,np.stack([t for i,s,t in rows])


def digits(scores):
    return "".join(map(str,scores.argmax(-1)))


def revise(old,second,proposal,groups,peers):
    # Only a one-digit disagreement can change a draft. No punctuation
    # transfer and no propagation of suffixes from other rows.
    if not proposal or len(proposal)!=8 or proposal[4]!=".":
        return old
    candidate = proposal[:4]+proposal[5:]
    if not candidate.isascii() or not candidate.isdigit():
        return old
    changes = [j for j in range(7) if old[j]!=candidate[j]]
    if len(changes)!=1:
        return old
    if changes[0]<4:
        support = {p["row"]//2 for p in peers if p["prefix"]==candidate[:4]}
        if len(support)>=4 or second[:4]==candidate[:4]:
            return candidate
    elif second[4:]==candidate[4:] and sum(g[1]==second[4:] for g in groups)>=2:
        return candidate
    return old


def reconcile(draft,second,previous,challenge,groups):
    # Keep an independently corroborated competing whole read. For an
    # unchanged proposal, require both model disagreement and a matching
    # fraction reader. Never transfer the punctuation itself.
    if not challenge or len(challenge)!=8 or challenge[4]!=".":
        return draft
    candidate = challenge[:4]+challenge[5:]
    if (not candidate.isascii() or not candidate.isdigit() or candidate[:4]!=draft[:4]
            or sum(a!=b for a,b in zip(candidate,draft,strict=True))!=1):
        return draft
    if challenge!=previous or (draft[4:]!=second[4:] and any(g[1]==candidate[4:] for g in groups)):
        return candidate
    return draft


def main():
    import torch
    import microprint
    import shared_digits
    torch.set_num_threads(3)
    rows,x = inputs()
    first,one = predict(microprint,x)
    second,two = predict(shared_digits,x)
    _,_,_,_,cells,evidence,read,image,large = probe()
    boxes = {tuple(c["box"]):c for c in cells}
    witnesses = observations()
    fractions = {tuple(r["inputs"]["box"]):r["reads"] for r in collect("fractions")}
    if boxes.keys()!=fractions.keys() or boxes.keys()!=witnesses.keys():
        raise ValueError("Unmatched crops")
    fonts = atlases()
    records = {}
    for (i,s,_),a,b in zip(rows,first,second,strict=True):
        key = match(s,boxes)
        cell = boxes.pop(key)
        old,other = digits(a),digits(b)
        trial = read.get(key)
        value = old
        competing = None
        if trial:
            peers = [p for p in trial["peers"] if p["row"]//2!=i//6]
            value = revise(old,other,trial["proposal"],trial["groups"],peers)
            competing = propose(cell,trial,witnesses[key],image,large,fractions[key],
                                evidence[key],fonts)["proposal"]
            value = reconcile(value,other,trial["proposal"],competing,trial["groups"])
        records[i] = dict(s,first=old,second=other,draft=value,challenge=competing)
    if boxes or len(read)!=44:
        raise ValueError("Unmatched optical evidence")
    paper, = [p for p in split()[1] if p["sha256"]==SHA]
    truth = [s.replace(".","") for row in paper["reference"] for s in row.split()]
    if len(truth)!=66 or set(records)!={i for i,v in enumerate(truth) if v!="-"}:
        raise ValueError("Grid mismatch")
    lost = [(i,j) for i,r in records.items()
            for j,c in enumerate(truth[i]) if r["first"][j]==c!=r["draft"][j]]
    prior_losses = [i for i,r in records.items() if r["challenge"] and
                    r["challenge"].replace(".","")==truth[i]!=r["draft"]]
    for name in ("first","second","draft"):
        errors = [(i,j) for i,r in records.items()
                  for j,(c,d) in enumerate(zip(truth[i],r[name],strict=True)) if c!=d]
        pairs = [p+1 for p in range(11) if not any(i//6==p for i,j in errors)]
        print(name,322-len(errors),46-len({i for i,j in errors}),pairs,errors)
    print("lost",lost,"earlier whole drafts lost",prior_losses)
    (OUT/"fusion.json").write_text(json.dumps(dict(review_only=True,source=SHA,
        weights=[one,two],records=records,digit_pairs=pairs,lost=lost),indent=2)+"\n")
    if lost or errors or prior_losses:
        raise SystemExit("Incomplete digit drafts or regression")


if __name__=="__main__":
    main()
