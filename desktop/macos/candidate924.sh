#!/bin/bash
set -eu
dir=.build/924/minilm
url=https://huggingface.co/cross-encoder/nli-MiniLM2-L6-H768/resolve/b95119ce93d3e065de6214e38cd4a97b0f2f2c6d
mkdir -p "$dir/nli"
for name in config.json tokenizer.json onnx/model_qint8_arm64.onnx; do
    path="$dir/nli/${name##*/}"
    if [[ "$name" == *.onnx ]]; then path="$dir/nli/model.onnx"; fi
    if [[ ! -s "$path" ]]; then
        curl --retry 2 -fsSL "$url/$name" -o "$path.tmp"
        mv "$path.tmp" "$path"
    fi
    shasum -a 256 "$path"
done
if [[ ! -e "$dir/qa" ]]; then ln -s ../../921/qa "$dir/qa"; fi
