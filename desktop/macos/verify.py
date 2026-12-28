"""Offline span validation and claim classification. No model hub or network client."""
import json
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer


class Verifier:
    def __init__(self, root, ranker=None):
        self.root = Path(root)
        self.ranker = Path(ranker) if ranker is not None else self.root.parent / "Ranker"
        self.models = {name: self._load(name) for name in ("qa", "nli")}
        config = json.loads((self.root / "nli/config.json").read_text())
        self.labels = [config["id2label"][str(i)].lower() for i in range(3)]
        assert set(self.labels) == {"entailment", "neutral", "contradiction"}

    def _load(self, name):
        options = ort.SessionOptions()
        options.intra_op_num_threads = 3
        options.inter_op_num_threads = 1
        folder = self.ranker if name == "ranker" else self.root / name
        tokens = Tokenizer.from_file(str(folder / "tokenizer.json"))
        tokens.enable_truncation(max_length=384 if name == "ranker" else 512)
        session = ort.InferenceSession(str(folder / "model.onnx"), options, providers=["CPUExecutionProvider"])
        return tokens, session

    def secondary(self, question, text):
        if "secondary" not in self.models:
            self.models["secondary"] = self._load("secondary")
        return self.span(question, text, "secondary")

    @lru_cache(maxsize=96)
    def relevance(self, question, text):
        if "ranker" not in self.models:
            self.models["ranker"] = self._load("ranker")
        _, logits = self.infer("ranker", question, text)
        return float(logits[0].item())

    def infer(self, name, left, right):
        tokenizer, session = self.models[name]
        row = tokenizer.encode(left, right)
        inputs = {"input_ids": row.ids, "attention_mask": row.attention_mask, "token_type_ids": row.type_ids}
        return row, session.run(None, {item.name: np.array([inputs[item.name]], dtype=np.int64)
                                        for item in session.get_inputs()})

    @lru_cache(maxsize=96)
    def nli(self, evidence, claim):
        _, logits = self.infer("nli", evidence, claim)
        x = logits[0][0]
        probs = np.exp(x - np.max(x))
        return dict(zip(self.labels, (probs / sum(probs)).tolist()))

    @lru_cache(maxsize=96)
    def span(self, question, text, model="qa"):
        encoding, (start, end) = self.infer(model, question, text)
        start, end = start[0], end[0]
        context = np.flatnonzero(np.array([s == 1 for s in encoding.sequence_ids]))
        if not len(context):
            return {"span": "", "margin": -1000.0, "margins": [], "alternatives": []}
        # Compare one legal contiguous span to the model's no-answer token.
        starts = context[:, None]
        ends = starts + np.arange(40)
        scores = np.where(ends <= context[-1], start[starts] + end[np.minimum(ends, len(end)-1)], -np.inf)
        i, width = np.unravel_index(np.argmax(scores), scores.shape)
        a = context[i]
        offsets = encoding.offsets
        span = text[offsets[a][0]:offsets[a + width][1]].strip()
        alternatives, margins = [], []
        for idx in np.argsort(scores.ravel())[-16:][::-1]:
            row, length = np.unravel_index(idx,scores.shape)
            token = context[row]
            if token+length > context[-1]: continue
            candidate = text[offsets[token][0]:offsets[token+length][1]].strip()
            if candidate and candidate not in alternatives:
                alternatives.append(candidate)
                margins.append(float(scores[row,length]-start[0]-end[0]))
            if len(alternatives)==5: break
        return {"span": span, "alternatives":alternatives, "margins":margins, "margin": float(scores[i, width] - start[0] - end[0])}

    def check(self, question, texts):
        options = [dict(self.span(question, text), index=i) for i, text in enumerate(texts)]
        best = max(options, key=lambda item: item["margin"])
        claim = f'The answer to "{question}" is {best["span"]}.'
        return {**best, **self.nli(texts[best["index"]], claim)}


def decide(signal, proposed, threshold):
    span = signal["span"]
    agreement = bool(proposed) and proposed.strip().casefold() == span.casefold()
    cutoff = threshold - (1 if agreement else 0)
    if signal["margin"] < cutoff or signal["contradiction"] >= 0.65:
        return ""
    return span if any(c.isalnum() for c in span) else ""


if __name__ == "__main__":
    verifier = Verifier(Path(__file__).resolve().parent)
    sys.path.insert(0,str(Path(__file__).resolve().parent))
    from precision927 import decide927, preflight
    from precision928 import decide928, screen928
    from science927 import classify

    def load(name):
        return json.loads(Path(__file__).with_name(name).read_text())
    profiles = {}
    science = load("science927.json")
    fit = load("confidence927.json")
    gate = load("answerability928.json")
    if gate["edition"] != fit["edition"]:
        raise ValueError("Answerability profile does not match the installed reader")

    for line in sys.stdin.buffer:
        try:
            payload = json.loads(line)
            strict30 = payload.get("strict30") is True
            strict29 = strict30 or payload.get("strict29") is True
            strict28 = strict29 or payload.get("strict28") is True
            strict27 = strict28 or payload.get("strict27") is True
            version = "933" if strict30 else "932" if strict29 else "931"
            if strict28 and version not in profiles:
                profiles[version] = load(f"span{version}.json")
            if payload.get("screen"):
                query = payload["query"]
                result = [screen928(gate, query, text) if strict27 else preflight(query, text)
                          for text in payload["texts"]]
            elif "claim" in payload:
                classifier = classify
                if strict28:
                    from evidence931 import classify as classifier
                if strict29:
                    from evidence932 import classify as classifier
                if strict30:
                    from evidence933 import classify as classifier
                result = (classifier(verifier,payload["claim"],payload["text"],science)
                          if payload.get("scientific") else verifier.nli(payload["text"],payload["claim"]))
            else:
                decide_policy = decide928 if strict27 else decide927
                options = {"gate": gate} if strict27 else {}
                if strict28:
                    options.update(profiles=profiles[version], strict29=strict29, strict30=strict30)
                result = decide_policy(verifier, payload["query"], payload["texts"], payload.get("proposed", ""),
                                       fit, books=payload.get("books"), digests=payload.get("digests"),
                                       academic=payload.get("academic"), **options)

            print(json.dumps(result, allow_nan=False), flush=True)
        except Exception as error:
            print(json.dumps({"error": type(error).__name__}), flush=True)
