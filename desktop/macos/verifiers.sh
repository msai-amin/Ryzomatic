#!/bin/bash
set -euo pipefail
dest="$1/Verifier"
mkdir -p .build/921/{qa,nli} "$dest"/{qa,nli}
asset() {
    local file=".build/921/$1/$2" url
    if [[ "$1" == qa && "$variant" == pro ]]; then
        file=".build/922/candidates/qa/$2"
        mkdir -p "$(dirname "$file")"
    fi
    if [[ ! -s "$file" ]]; then
        if [[ "$1" == qa && "$variant" == pro ]]; then
            url="onnx-community/deberta-v3-large-squad2-ONNX/resolve/805850f381c0c1f8d6c6515120a3c2646d77f151/$2"
            url=${url/%model.onnx/onnx\/model_int8.onnx}
        elif [[ "$1" == qa ]]; then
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
variant=std
if [[ "$2" == Research-Pro ]]; then
variant=pro
asset qa config.json ae0fbbc8547ad31e92b3caf8795ba91e628ae81d83edccaf75bbce98adf3ae48
asset qa model.onnx 55e46df050523d2c4ebc0038ec62d3a987c63fcf6ae5dec2b62fb07cddc90b1c
asset qa tokenizer.json 1041de0c9a0ffeedccc98ec90d2375d9b465aeb7de0caadb00723ff0bdc0ef13
cp Reader-MIT.txt "$dest/qa/LICENSE"
else
asset qa config.json 963a7cc92d3d661821cfbeb87a6e1be54ec9081ef9f9780306275fbe57605a0e
asset qa model.onnx 204a84036a76ec7dafad3a4613f9425316b0308d77ad88326795fef6eb64b718
asset qa tokenizer.json fb35154b5c214e4235de078bfd0890777e06bce973689112c1d06a9157ed0288
fi
asset nli config.json 885d0dceae8fa5c136da9209121ec9eb11160488e840de3bc1f29353674e5712
asset nli model.onnx a1da6815c8da542d16381c7d84892d409b4b6604d655bb3054ecb15dd8714e6e
asset nli tokenizer.json 5124ef2ead1a10a717703bc436de7f353da76d6340e4587719b42b1693707964
cp verify.py precision926.py science926.py science926.json precision925.py precision924.py arbitrate.py fit923.py evidence923.py calibration-std.json science-weights.json "$dest/"
if [[ "$variant" == pro ]]; then cp calibration-pro.json "$dest/"; fi
cp "policy-$variant.json" "$dest/policy.json"
cp "scholar926-$variant.json" "$dest/scholar926.json"
cp "confidence926-$variant.json" "$dest/confidence926.json"
cp "confidence-$variant.json" "$dest/confidence.json"
cp .build/Apache-2.0.txt "$dest/nli/LICENSE"
printf '%s\n' '{"query":"Where is the museum?","texts":["The museum is in London."]}' |
    "$1/Piper/runtime/bin/python" -I -B "$dest/verify.py" | jq -e '.answer=="London"'
