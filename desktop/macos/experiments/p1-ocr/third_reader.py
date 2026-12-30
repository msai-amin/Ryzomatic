"""Unconstrained intact OCR. No proposals, reference text or column priors."""

import argparse
import hashlib
import json
import math

import cv2
import numpy as np
from PIL import Image

from artifacts import ROOT
from paired_gate import digest


OUT = ROOT/"third-reader"
MODEL = OUT/"en_PP-OCRv5_rec_mobile.onnx"
SHA = "c3461add59bb4323ecba96a492ab75e06dda42467c9e3d0c18db5d1d21924be8"


def decode(scores,alphabet):
    if (scores.ndim!=2 or scores.shape[1]!=len(alphabet) or not np.isfinite(scores).all()
            or not np.allclose(scores.sum(1),1,atol=.001) or scores.min()<0):
        raise ValueError("Invalid CTC probabilities")
    previous = 0
    text,confidence = [],[]
    for row in scores:
        index = int(np.argmax(row))
        if index and index!=previous:
            text.append(alphabet[index])
            confidence.append(round(float(row[index]),6))
        previous = index
    return dict(text="".join(text),scores=confidence)


def recognizer():
    import onnxruntime as ort

    if digest(MODEL)!=SHA:
        raise ValueError("Unexpected reader weights")
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(str(MODEL),sess_options=options,
                                   providers=["CPUExecutionProvider"])
    alphabet = [""]+session.get_modelmeta().custom_metadata_map["character"].splitlines()+[" "]
    key = session.get_inputs()[0].name

    def read(tile):
        if tile.ndim!=2 or not tile.size or tile.dtype!=np.uint8:
            raise ValueError("Expected grayscale crop")
        width = math.ceil(48*tile.shape[1]/tile.shape[0])
        canvas = np.zeros((1,3,48,max(width,320)),np.float32)
        canvas[0,:,:,:width] = cv2.resize(tile,(width,48)).astype(np.float32)/127.5-1
        scores, = session.run(None,{key:canvas})
        return decode(scores[0],alphabet)
    return read


def primary():
    from paired_witness import SCAN, observations, prepare

    raw = Image.open(ROOT/"restoration"/("scan-"+SCAN+"-flat.png")).convert("L")
    detail = Image.open(ROOT/"print-check"/("scan-"+SCAN+"-flat-detail.png")).convert("L")
    for box,record in observations().items():
        coarse = np.asarray(raw.crop(record["local"]))
        large = np.asarray(detail.crop(record["rect"]))
        yield dict(box=list(box)),[coarse,large,prepare(large)]


def fractions():
    from lattice_review import strips
    from paired_witness import SCAN, observations

    raw = Image.open(ROOT/"restoration"/("scan-"+SCAN+"-flat.png")).convert("L")
    detail = Image.open(ROOT/"print-check"/("scan-"+SCAN+"-flat-detail.png")).convert("L")
    for box,r in observations().items():
        low = np.asarray(raw.crop(r["local"]))
        fine = np.asarray(detail.crop(r["rect"]))
        pair = strips(low,fine)
        if not pair:
            raise ValueError("Missing punctuation evidence")
        part = pair[1]
        part = part[(part<150).any(1)][:,(part<150).any(0)]
        enlarged = cv2.resize(part,None,fx=7,fy=7,interpolation=cv2.INTER_CUBIC)
        views = [np.pad(enlarged,((n,n),(7,7)),constant_values=255) for n in (3,6)]
        yield dict(box=list(box)),views


def archive():
    from edition_audit import OUT as EDITION, SHA as ARCHIVE_SHA, ARCHIVE, regions

    if digest(ARCHIVE)!=ARCHIVE_SHA:
        raise ValueError("Changed archival print")
    raw = np.asarray(Image.open(EDITION/"page.png").convert("L"))
    detail = Image.open(EDITION/"enlarged.png").convert("L")
    for r,tile in regions(raw):
        x,y,z,b = r["box"]
        rect = [2*(x-730),2*(y-2600),2*(z-730),2*(b-2600)]
        yield r,[tile,np.asarray(detail.crop(rect))]


def physical():
    from physical_marks import MANIFEST, SHA as MANIFEST_SHA, render, tiles

    if digest(MANIFEST)!=MANIFEST_SHA:
        raise ValueError("Changed physical benchmarks")
    for paper in json.loads(MANIFEST.read_bytes()):
        gray,raster = render(paper,False)
        for box,tile in tiles(gray,paper["regions"]):
            x,y,w,h = cv2.boundingRect((tile<145).astype(np.uint8))
            if not h:
                raise ValueError("Missing physical ink")
            yield dict(source=paper["sha256"],raster=raster,box=box),[tile,tile[y:y+h,x:x+w]]


SETS = dict(primary=primary,archive=archive,physical=physical,fractions=fractions)


def validate_read(r):
    if (not isinstance(r["text"],str) or len(r["scores"])!=len(r["text"])
            or not all(0<=v<=1 for v in r["scores"])):
        raise ValueError("Invalid character scores")


def collect(name,run=False):
    path = OUT/(name+".json")
    if digest(MODEL)!=SHA:
        raise ValueError("Reader hash mismatch")
    if run:
        read = recognizer()
        records = []
    else:
        saved = json.loads(path.read_bytes())
        if saved["model"]!=SHA or saved["set"]!=name or not saved["review_only"]:
            raise ValueError("Incompatible reader evidence")
        records = saved["records"]
    count = 0
    for meta,views in SETS[name]():
        hashes = [hashlib.sha256(t.tobytes()).hexdigest() for t in views]
        inputs = dict(meta,shapes=[list(t.shape) for t in views],hashes=hashes)
        if run:
            records.append(dict(inputs=inputs,reads=[read(t) for t in views]))
        if (count>=len(records) or records[count]["inputs"]!=inputs or
                len(records[count]["reads"])!=len(views)):
            raise ValueError("Displaced or missing view")
        for r in records[count]["reads"]:
            validate_read(r)
        count += 1
    if not count or count!=len(records):
        raise ValueError("Wrong number of crops")
    if run:
        path.write_text(json.dumps(dict(model=SHA,set=name,records=records,
                                        review_only=True),allow_nan=False)+"\n")
    return records


if __name__=="__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("name",choices=SETS)
    cli.add_argument("--run",action="store_true")
    args = cli.parse_args()
    print(args.name,len(collect(args.name,args.run)),"blind crops")
