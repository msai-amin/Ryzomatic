#!/bin/bash
# Evaluation only. Never install third-party conversion weights into the app.
set -eu
fetch() {
    dir=.build/922/candidates/$1
    mkdir -p "$dir"
    for name in config.json tokenizer.json "$3"; do
        dest="$dir/${name##*/}"
        [[ "$name" == *.onnx ]] && dest="$dir/model.onnx"
        if [[ ! -s "$dest" ]]; then
            curl --retry 2 --max-time 220 -fsSL "https://huggingface.co/$2/$name" -o "$dest.partial" || return 1
            mv "$dest.partial" "$dest"
        fi
        shasum -a 256 "$dest"
    done
}
fetch qa onnx-community/deberta-v3-large-squad2-ONNX/resolve/805850f381c0c1f8d6c6515120a3c2646d77f151 onnx/model_int8.onnx || echo "QA unavailable"
fetch nli cross-encoder/nli-deberta-v3-large/resolve/bab4bc7178836f731dcfd18c06ca9def0a137712 onnx/model_qint8_arm64.onnx || echo "NLI unavailable"
fetch sci hitenn577/sciverify-nli-scifact-onnx/resolve/18e9127613efc7f6925e0cbca5df8539ab756e85 onnx/model_quantized.onnx || echo "SciFact unavailable"
fetch rank sudhanshu746/bge-reranker-v2-m3-quant-onnx/resolve/eb59f520ef1f92ea9a140639e3969ae2f84eaa13 model.onnx || echo "BGE unavailable"
if [[ ! -s .build/922/candidates/rank/model.onnx.data ]]; then
    curl -fsSL --retry 2 https://huggingface.co/sudhanshu746/bge-reranker-v2-m3-quant-onnx/resolve/eb59f520ef1f92ea9a140639e3969ae2f84eaa13/model.onnx.data -o .build/922/candidates/rank/model.onnx.data.tmp
    mv .build/922/candidates/rank/model.onnx.data{.tmp,}
fi
