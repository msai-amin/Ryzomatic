#!/bin/bash
set -euo pipefail
dest="$1/Verifier"
mkdir -p .build/921/{qa,nli} "$dest"/{qa,nli}
asset() {
    local file=".build/921/$1/$2" url
    if [[ "$1" == qa && "$reader" == pro ]]; then
        file=".build/922/candidates/qa/$2"
        mkdir -p "$(dirname "$file")"
    fi
    if [[ ! -s "$file" ]]; then
        if [[ "$1" == qa && "$reader" == pro ]]; then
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
    cp "$file" "$dest/${4:-$1}/"
}
variant=std
reader=std
deberta=qa
if [[ "$2" == Standard ]]; then
    asset qa config.json 963a7cc92d3d661821cfbeb87a6e1be54ec9081ef9f9780306275fbe57605a0e
    asset qa model.onnx 204a84036a76ec7dafad3a4613f9425316b0308d77ad88326795fef6eb64b718
    asset qa tokenizer.json fb35154b5c214e4235de078bfd0890777e06bce973689112c1d06a9157ed0288
    deberta=secondary
    mkdir -p "$dest/secondary"
elif [[ "$2" == Research-Pro ]]; then
    variant=pro
else
    exit 2
fi
reader=pro
asset qa config.json ae0fbbc8547ad31e92b3caf8795ba91e628ae81d83edccaf75bbce98adf3ae48 "$deberta"
asset qa model.onnx 55e46df050523d2c4ebc0038ec62d3a987c63fcf6ae5dec2b62fb07cddc90b1c "$deberta"
asset qa tokenizer.json 1041de0c9a0ffeedccc98ec90d2375d9b465aeb7de0caadb00723ff0bdc0ef13 "$deberta"
cp Reader-MIT.txt "$dest/$deberta/LICENSE"
asset nli config.json 885d0dceae8fa5c136da9209121ec9eb11160488e840de3bc1f29353674e5712
asset nli model.onnx a1da6815c8da542d16381c7d84892d409b4b6604d655bb3054ecb15dd8714e6e
asset nli tokenizer.json 5124ef2ead1a10a717703bc436de7f353da76d6340e4587719b42b1693707964
cp verify.py precision927.py science927.py science927.json precision926.py science926.py precision925.py precision924.py arbitrate.py fit923.py evidence923.py "$dest/"
cp "confidence927-$variant.json" "$dest/confidence927.json"
cp evidence931.py evidence932.py evidence933.py "$dest/"
cp "span933-$variant.json" "$dest/span933.json"
cp "span932-$variant.json" "$dest/span932.json"
cp "span931-$variant.json" "$dest/span931.json"
cp answerability928.py premise928.py semantic928.py precision928.py "$dest/"
if [[ "$variant" == pro ]]; then
    test -s "$1/Ranker/model.onnx"
    test -s "$1/Ranker/tokenizer.json"
    mkdir -p "$dest/secondary"
    reader=std
    asset qa config.json 963a7cc92d3d661821cfbeb87a6e1be54ec9081ef9f9780306275fbe57605a0e secondary
    asset qa model.onnx 204a84036a76ec7dafad3a4613f9425316b0308d77ad88326795fef6eb64b718 secondary
    asset qa tokenizer.json fb35154b5c214e4235de078bfd0890777e06bce973689112c1d06a9157ed0288 secondary
    cp pro928.py "$dest/"
    cp verifier928-pro.json "$dest/answerability928.json"
else
    cp answerability928-std.json "$dest/answerability928.json"
fi
cp .build/Apache-2.0.txt "$dest/nli/LICENSE"
printf '%s\n' '{"query":"Where is the museum?","texts":["The museum is in London."]}' \
    '{"strict30":true,"query":"Where is the museum?","texts":["The museum is in London."]}' \
    '{"strict29":true,"query":"Where is the museum?","texts":["The museum is in London."]}' \
    '{"strict28":true,"query":"Where is the museum?","texts":["The museum is in London."]}' \
    '{"strict27":true,"query":"Where is the museum?","texts":["The museum is in London."]}' |
    "$1/Piper/runtime/bin/python" -I -B "$dest/verify.py" | jq -es 'length==5 and all(.answer=="London")'
