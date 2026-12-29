"""Independent image-only detection and recognition; never loads references."""

import argparse
import json
import time

import cv2
import numpy as np
import onnxruntime as ort
from PIL import Image
from tokenizers import Tokenizer

from artifacts import ROOT, load_page
from predict import crop_box, weights


def session(name):
    options = ort.SessionOptions()
    options.intra_op_num_threads = 8
    options.add_session_config_entry("session.intra_op.allow_spinning", "0")
    return ort.InferenceSession(str(weights(name)), sess_options=options, providers=["CPUExecutionProvider"])


class Detector:
    def __init__(self):
        self.model = session("MFD/mfd-v20240618.onnx")

    def __call__(self, image):
        scale = 768 / max(image.size)
        w, h = (round(n * scale) for n in image.size)
        x0, y0 = (768-w)//2, (768-h)//2
        canvas = Image.new("RGB", (768, 768), (114, 114, 114))
        canvas.paste(image.resize((w, h), Image.Resampling.BILINEAR), (x0, y0))
        pixels = np.asarray(canvas, dtype=np.float32).transpose(2, 0, 1)[None] / 255
        output = self.model.run(["output0"], {"images": pixels})[0][0].T
        boxes, scores, labels = [], [], []
        for x, y, width, height, inline, display in output:
            confidence = float(max(inline, display))
            if confidence <= .5:
                continue
            boxes.append([float(x-width/2), float(y-height/2), float(width), float(height)])
            scores.append(confidence)
            labels.append("inline" if inline > display else "display")
        results = []
        for index in cv2.dnn.NMSBoxes(boxes, scores, .5, .45):
            x, y, width, height = boxes[index]
            box = ((x-x0)*image.width/w, (y-y0)*image.height/h,
                   (x+width-x0)*image.width/w, (y+height-y0)*image.height/h)
            area = crop_box(image, box, pad=3)
            if area[2] > area[0] and area[3] > area[1]:
                results.append(dict(box=area, kind=labels[index], confidence=scores[index]))
        return sorted(results, key=lambda item: (item["box"][1], item["box"][0]))


def preprocess(image):
    gray = np.asarray(image.convert("L"), dtype=np.float32)
    if np.ptp(gray) == 0:
        return None
    y, x = np.where((gray-gray.min()) * 255 / np.ptp(gray) < 200)
    image = image.crop((x.min(), y.min(), x.max()+1, y.max()+1))
    # Fit the formula to the long side. Avoid unbounded intermediate
    # enlargement of extremely wide expressions before thumbnailing.
    w, h = (max(1, int(n * 768 / max(image.size))) for n in image.size)
    canvas = Image.new("RGB", (768, 768))
    canvas.paste(image.resize((w, h), Image.Resampling.BICUBIC), ((768-w)//2, (768-h)//2))
    pixels = np.asarray(canvas, dtype=np.float32).transpose(2, 0, 1)[None]
    return (pixels / 255 - .7931) / .1738


class FormulaNet:
    def __init__(self):
        self.encoder = session("PP/encoder.onnx")
        self.decoder = session("PP/decoder_model_merged.onnx")
        self.tokenizer = Tokenizer.from_file(str(weights("PP/tokenizer.json")))
        self.cache = [item.name for item in self.decoder.get_inputs()[2:]]

    def decode(self, crop, *, max_tokens=256):
        pixels = preprocess(crop)
        if pixels is None:
            return "", "blank"
        enc, = self.encoder.run(None, {"pv": pixels})
        feed = {"enc": enc, "ids": np.array([[2]], dtype=np.int64)}
        feed.update({k: np.empty((1, 16, 0, 32), dtype=np.float32) for k in self.cache})
        tokens = []
        for _ in range(max_tokens):
            token, *state = self.decoder.run(None, feed)
            value = token.item()
            if value == 2:
                return self.tokenizer.decode(tokens, skip_special_tokens=True).strip(), "end"
            tokens.append(value)
            feed.update(zip(self.cache, state, strict=True))
            feed["ids"] = token.reshape(1, 1)
        return "", "limit"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["detected", "native"])
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    mode = args.mode
    detector = Detector() if mode == "detected" else None
    decoder = FormulaNet()
    for group in ("old_scans_math", "arxiv_math"):
        target = ROOT / mode / group
        target.mkdir(parents=True, exist_ok=True)
        paths = sorted((ROOT / "input" / group).glob("*.pdf.json"))
        if not paths:
            raise ValueError(f"No exported pages: {group}")
        for path in paths:
            page, fingerprint = load_page(path)
            if args.only_new and (target / path.name).exists():
                if json.loads((target / path.name).read_bytes())["fingerprint"] != fingerprint:
                    raise ValueError(f"Stale result: {path}")
                continue
            image = Image.open(path.with_suffix(".png")).convert("RGB")
            start = time.perf_counter()
            inline_count = 0
            if detector:
                # Match PaperEquation's displayed-equation scope. Keep the full
                # page reference denominator even for missed/inline expressions.
                proposals = detector(image)
                regions = [r for r in proposals if r["kind"] == "display"]
                inline_count = len(proposals) - len(regions)
            else:
                regions = [dict(box=crop_box(image, b), kind="native") for b in page["regions"]]
            drafts = []
            for region in regions:
                text, region["stop"] = decoder.decode(image.crop(region["box"]))
                drafts.append(text)
            result = dict(digest=page["digest"], fingerprint=fingerprint, regions=regions, inline=inline_count,
                          math=drafts, seconds=time.perf_counter()-start)
            (target / path.name).write_text(json.dumps(result, allow_nan=False))
            print(path.name, len(regions), round(result["seconds"], 2), flush=True)


if __name__ == "__main__":
    main()
