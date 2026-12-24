#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
base=https://huggingface.co/Xenova/ms-marco-MiniLM-L-6-v2/resolve/a09144355adeed5f58c8ed011d209bf8ee5a1fec
mkdir -p .build/ranker92 "$1/Ranker"
asset() {
    local file=".build/ranker92/$2"
    if [[ ! -s "$file" ]]; then
        curl --retry 3 -fsSL "$base/$1" -o "$file.tmp"
        mv "$file.tmp" "$file"
    fi
    test "$(shasum -a 256 "$file" | cut -d' ' -f1)" = "$3"
    cp "$file" "$4/"
}
asset onnx/model_quantized.onnx model.onnx e9d8ebf845c413e981c175bfe49a3bfa9b3dcce2a3ba54875ee5df5a58639fbe "$1/Ranker"
asset tokenizer.json tokenizer.json d241a60d5e8f04cc1b2b3e9ef7a4921b27bf526d9f6050ab90f9267a1f9e5c66 "$1/Ranker"
cp rerank.py "$1/Ranker/"
cp .build/Apache-2.0.txt "$1/Ranker/LICENSE"
uv pip install --python "$2" --target .build/rankdeps92 --no-deps --only-binary :all: tokenizers==0.21.4
rsync -a --exclude=__pycache__ .build/rankdeps92/ "$1/Piper/runtime/lib/python3.12/site-packages/"
printf '%s\n' '["knowledge",["academic knowledge"]] ' | "$1/Piper/runtime/bin/python" -I -B "$1/Ranker/rerank.py" | jq -e 'length==1 and (.[0]|type)=="number"'
