"""Offline predictions. Reads only frozen page inputs and local weights."""

import argparse
import hashlib
import json
import math
import time

import numpy as np
import onnxruntime as ort
from PIL import Image

from artifacts import ROOT, load_page

WEIGHTS = {
    "detect/onnx/model.onnx": "5be82ec9d157814ea8616588398d7baec17aed0780b870f7adf24b280ee1b5aa",
    "structure/onnx/model.onnx": "72cc56f6db91132df16fb7f99b2b7033a287948d6c5656ecbbec195db0caad03",
    "formula/image_resizer.onnx": "e0b075c39700f64d50400f39c8fc186bbb3b5d84d31864008313f376603aca9d",
    "formula/encoder.onnx": "01bf5dc25539ca0cd5b1bd29296ea495977a6ba5f629dc4178277809d26e5e7d",
    "formula/decoder.onnx": "bd695497bf1b22279b7626f5916c79226e1e244c84355f8da7edfd2d921d0072",
    "formula/tokenizer.json": "1dc27b18d6a518d0d5ff3f4bb7bd98521fe80ad39e5b2a246d4109f1bb9d5019",
    "MFD/mfd-v20240618.onnx": "51a8854743b17ae654729af8db82a630c1ccfa06debf4856c8b28055f87d02c1",
    "PP/decoder_model_merged.onnx": "32bacaf0d3d5a2de4847e20b91e67b40cccbe3d8aa19a7c9ef3e4e57d4ed201c",
    "PP/encoder.onnx": "4b749a6ffe6f2053c9684d2e50120413e8023c99f21e51518e6c8d0f575ba404",
    "PP/tokenizer.json": "2811d82701ec97c192fa256aa2b4516929373870ae660326cc5b1dc879b95ff2",
    "MFR/encoder_model.onnx": "080a3f660f08bc9ebcacdd96e34be6b6400f8c7e62d7cd0dd8251badc37f610b",
    "MFR/decoder_model.onnx": "917deb98e91a0453c5f234f58a0f32f9fb037de8527c7eb4ed394daf9e692f2a",
    "MFR/tokenizer.json": "4ffbeb2143e6a38324bb6111b7a8109530d38a076a8439aa5777535f0a32758a",
}


def weights(name):
    path = ROOT / name
    with path.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != WEIGHTS[name]:
            raise ValueError(f"Unexpected model: {path}")
    return path


def crop_box(image, box, pad=0):
    x, y, right, bottom = box
    return (max(0, math.floor(x)-pad), max(0, math.floor(y)-pad),
            min(image.width, math.ceil(right)+pad), min(image.height, math.ceil(bottom)+pad))


def boxes(session, image):
    # Single image, no batch padding. Both pinned ONNX exports take pixel_values only.
    ratio = 800 / max(image.size)
    size = tuple(max(1, round(v * ratio)) for v in image.size)
    pixels = np.asarray(image.resize(size, Image.Resampling.BILINEAR)) / 255
    pixels = (pixels - [.485, .456, .406]) / [.229, .224, .225]
    logits, coords = session.run(["logits", "pred_boxes"],
                                 {"pixel_values": pixels.transpose(2, 0, 1)[None].astype("float32")})
    p = np.exp(logits[0] - logits[0].max(axis=1, keepdims=True))
    p /= p.sum(axis=1, keepdims=True)
    for scores, (cx, cy, w, h) in zip(p, coords[0], strict=True):
        label = int(scores.argmax())
        if label == len(scores)-1 or scores[label] < .5:
            continue
        yield label, ((cx-w/2)*image.width, (cy-h/2)*image.height,
                      (cx+w/2)*image.width, (cy+h/2)*image.height)


def contains(box, x, y):
    return box[0] <= x < box[2] and box[1] <= y < box[3]


def grid(objects, tokens, offset):
    rows = sorted((b for k, b in objects if k == 2), key=lambda b: b[1]+b[3])
    cols = sorted((b for k, b in objects if k == 1), key=lambda b: b[0]+b[2])
    spans = [b for k, b in objects if k in (4, 5)]
    if not rows or not cols:
        return []
    cells = [[[] for _ in cols] for _ in rows]
    for token in tokens:
        left, top, right, bottom = token["box"]
        x, y = (left+right)/2-offset[0], (top+bottom)/2-offset[1]
        if any(contains(b, x, y) for b in spans):
            continue
        rs = [i for i, b in enumerate(rows) if contains(b, x, y)]
        cs = [i for i, b in enumerate(cols) if contains(b, x, y)]
        if len(rs) == len(cs) == 1:
            cells[rs[0]][cs[0]].append(token)
    # Do not join OCR fragments, collapse empty positions or invent missing values.
    return [[c[0] if len(c) == 1 else None for c in row] for row in cells]


class Tables:
    def __init__(self):
        self.detector, self.structure = [
            ort.InferenceSession(str(weights(f"{name}/onnx/model.onnx")), providers=["CPUExecutionProvider"])
            for name in ("detect", "structure")
        ]

    def __call__(self, image, page):
        grids = []
        detections = []
        for label, box in boxes(self.detector, image):
            if label != 0:  # rotated tables are unsupported
                continue
            area = crop_box(image, box, 20)
            if area[2] <= area[0] or area[3] <= area[1]:
                continue
            objects = list(boxes(self.structure, image.crop(area)))
            cells = grid(objects, page["tokens"], area)
            if cells:
                grids.append(cells)
                detections.append(crop_box(image, box))
        return {"grids": grids, "detections": detections}


class Formula:
    def __init__(self):
        from rapid_latex_ocr import LaTeXOCR

        self.model = LaTeXOCR(
            image_resizer_path=weights("formula/image_resizer.onnx"),
            encoder_path=weights("formula/encoder.onnx"),
            decoder_path=weights("formula/decoder.onnx"),
            tokenizer_json=weights("formula/tokenizer.json"),
        )
        self.model.encoder_decoder.max_seq_len = 256

    def __call__(self, image, page):
        np.random.seed(0)
        drafts = []
        for region in page["regions"]:
            area = crop_box(image, region)
            text = ""
            if area[2] > area[0] and area[3] > area[1]:
                crop = image.crop(area)
                if crop.convert("L").getextrema()[0] < 245:
                    text, _ = self.model(np.asarray(crop))
            drafts.append(text.strip())
        return {"math": drafts}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("task", choices=["tables", "math"])
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    groups = ["tables"] if args.task == "tables" else ["old_scans_math", "arxiv_math"]
    model = Tables() if args.task == "tables" else Formula()
    for group in groups:
        output = ROOT / "predictions" / group
        output.mkdir(parents=True, exist_ok=True)
        files = sorted((ROOT / "input" / group).glob("*.pdf.json"))
        if not files:
            raise ValueError(f"No exported pages: {group}")
        for path in files:
            page, fingerprint = load_page(path)
            if args.only_new and (output / path.name).exists():
                if json.loads((output / path.name).read_bytes())["fingerprint"] != fingerprint:
                    raise ValueError(f"Stale result: {path}")
                continue
            image = Image.open(path.with_suffix(".png")).convert("RGB")
            start = time.perf_counter()
            result = model(image, page)
            result.update(digest=page["digest"], fingerprint=fingerprint, seconds=time.perf_counter()-start)
            (output / path.name).write_text(json.dumps(result, allow_nan=False))
            print(path.name, round(result["seconds"], 3), flush=True)


if __name__ == "__main__":
    main()
