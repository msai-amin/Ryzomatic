#!/bin/bash
set -euo pipefail
dest="$1/Verifier"
mkdir -p .build/921/{qa,nli} "$dest"/{qa,nli}
asset() {
    local file=".build/921/$1/$2" url
    if [[ ! -s "$file" ]]; then
        if [[ "$1" == qa ]]; then
            url="optimum/roberta-base-squad2/resolve/db07770d7fa024df076e60947b445b0b3290f8eb/$2"
        else
            url="cross-encoder/nli-deberta-v3-small/resolve/fa2804872c3b4bd748f38c0185cc85775361e735/$2"
            url=${url/%model.onnx/onnx\/model_qint8_arm64.onnx}
        fi
        curl --retry 3 -fsSL "https://huggingface.co/$url" -o "$file.tmp"
        mv "$file.tmp" "$file"
    fi
    test "$(shasum -a 256 "$file" | cut -d' ' -f1)" = "$3"
    cp "$file" "$dest/$1/"
}
asset qa config.json 963a7cc92d3d661821cfbeb87a6e1be54ec9081ef9f9780306275fbe57605a0e
asset qa model.onnx 204a84036a76ec7dafad3a4613f9425316b0308d77ad88326795fef6eb64b718
asset qa tokenizer.json fb35154b5c214e4235de078bfd0890777e06bce973689112c1d06a9157ed0288
asset nli config.json 885d0dceae8fa5c136da9209121ec9eb11160488e840de3bc1f29353674e5712
asset nli model.onnx a1da6815c8da542d16381c7d84892d409b4b6604d655bb3054ecb15dd8714e6e
asset nli tokenizer.json 5124ef2ead1a10a717703bc436de7f353da76d6340e4587719b42b1693707964
cp verify.py policy.json "$dest/"
cp .build/Apache-2.0.txt "$dest/nli/LICENSE"
printf '%s\n' '{"query":"Where is the museum?","texts":["The museum is in London."]}' |
    "$1/Piper/runtime/bin/python" -I -B "$dest/verify.py" | jq -e '.answer=="London"'
