"""Image-only math fallback. No reference text, execution of TeX or app access."""

import argparse
import hashlib
import json
import time

import numpy as np
from PIL import Image
from tokenizers import Tokenizer

from artifacts import ROOT, load_page
from fallback import intersects
from formula_net import Detector, session
from predict import weights


class MathRecognizer:
    """Greedy CPU adapter for the pinned Pix2Text MFR 1.5 ONNX pair."""

    def __init__(self):
        self.encoder = session("MFR/encoder_model.onnx")
        self.decoder = session("MFR/decoder_model.onnx")
        self.tokenizer = Tokenizer.from_file(str(weights("MFR/tokenizer.json")))

    def decode(self, image, max_tokens=192):
        low, high = image.convert("L").getextrema()
        if low == high:
            return "", "blank"
        resized = image.convert("RGB").resize((384, 384), Image.Resampling.BICUBIC)
        pixels = np.asarray(resized, dtype=np.float32).transpose(2, 0, 1)[None] / 127.5 - 1
        hidden, = self.encoder.run(None, {"pixel_values": pixels})
        ids = [1]
        for _ in range(max_tokens):
            logits, = self.decoder.run(None, {"encoder_hidden_states": hidden,
                                            "input_ids": np.array([ids], dtype=np.int64)})
            scores = logits[0, -1]
            if not np.isfinite(scores).all():
                raise ValueError("Non-finite math logits")
            token = int(scores.argmax())
            if token == 2:
                return self.tokenizer.decode(ids[1:]).strip(), "end"
            if token in (0, 1, 3, 4):
                return "", "unknown"
            ids.append(token)
        return "", "limit"


def candidates(base, proposals, width):
    regions = base["regions"] + base["extra"]["wide"]
    parents = {r["parent"] for r in regions if "parent" in r}
    retries = [dict(box=r["box"], kind=r["kind"], index=i)
               for i, (r, draft) in enumerate(zip(regions, base["latex"], strict=True))
               if not draft and i not in parents]
    occupied = [r["box"] for r in regions]
    extras = []
    for item in proposals:
        left, top, right, bottom = item["box"]
        if (item["kind"] == "inline" and item["confidence"] >= .55 and bottom-top >= 12
                and right-left >= max(width*.025, 1.35*(bottom-top))):
            extras.append(item)
    chosen = []
    for item in sorted(extras, key=lambda p: -(p["box"][2]-p["box"][0])*p["confidence"]):
        if not any(intersects(item["box"], b) for b in occupied):
            chosen.append({k: item[k] for k in ("box", "kind", "confidence")})
            occupied.append(item["box"])
            if len(chosen) == 8:
                break
    return retries + chosen


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only-new", action="store_true")
    args = parser.parse_args()
    detector, model = Detector(), MathRecognizer()
    for group in ("old_scans_math", "arxiv_math"):
        dest = ROOT / "specialist" / group
        dest.mkdir(parents=True, exist_ok=True)
        paths = sorted((ROOT / "scientific" / group).glob("*.pdf.json"))
        if not paths:
            raise ValueError(f"Missing inputs: {group}")
        for source in paths:
            path = ROOT / "input" / group / source.name
            page, key = load_page(path)
            raw = source.read_bytes()
            base = json.loads(raw)
            if base["fingerprint"] != key or base["digest"] != page["digest"] or not base["review_only"]:
                raise ValueError(f"Stale math inputs: {path}")
            if args.only_new and (dest / path.name).exists():
                saved = json.loads((dest / path.name).read_bytes())
                if saved["source"] != hashlib.sha256(raw).hexdigest():
                    raise ValueError(f"Changed math inputs: {path}")
                continue
            image = Image.open(path.with_suffix(".png")).convert("RGB")
            start = time.perf_counter()
            proposals = detector(image)
            drafts = []
            for region in candidates(base, proposals, image.width):
                text, stop = model.decode(image.crop(region["box"]))
                drafts.append(dict(region, raw=text, stop=stop))
            result = dict(source=hashlib.sha256(raw).hexdigest(), size=image.size, proposals=proposals,
                          drafts=drafts, review_only=True, seconds=time.perf_counter()-start)
            (dest / path.name).write_text(json.dumps(result, allow_nan=False))
            print(path.name, len(drafts), round(result["seconds"], 2), flush=True)


if __name__ == "__main__":
    main()
