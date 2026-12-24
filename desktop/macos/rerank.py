"""Local JSON-lines worker. Only reads the shipped tokenizer and ONNX weights."""
import json
import sys
from pathlib import Path
import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer

root = Path(__file__).resolve().parent
tokenizer = Tokenizer.from_file(str(root / "tokenizer.json"))
tokenizer.enable_truncation(max_length=384)
tokenizer.enable_padding()
options = ort.SessionOptions()
options.intra_op_num_threads = 3
model = ort.InferenceSession(str(root / "model.onnx"), options, providers=["CPUExecutionProvider"])
for line in sys.stdin.buffer:
    query, texts = json.loads(line)
    scores = []
    for i in range(0, len(texts), 8):
        rows = tokenizer.encode_batch([(query, text) for text in texts[i:i+8]])
        arrays = {"input_ids": [row.ids for row in rows],
                  "attention_mask": [row.attention_mask for row in rows],
                  "token_type_ids": [row.type_ids for row in rows]}
        inputs = {v.name: np.asarray(arrays[v.name], dtype=np.int64) for v in model.get_inputs()}
        scores.extend(model.run(None, inputs)[0].reshape(-1).tolist())
    print(json.dumps(scores, allow_nan=False), flush=True)
