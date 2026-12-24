#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root=.build/minilm
base=https://registry.ollama.ai/v2/library/all-minilm
model=manifests/registry.ollama.ai/library/all-minilm/22m
mkdir -p "$root/blobs" "$root/$(dirname "$model")"
if [[ ! -f "$root/$model" ]]; then
    curl --retry 3 -fsSL "$base/manifests/22m" -o "$root/manifest.tmp"
    mv "$root/manifest.tmp" "$root/$model"
fi
jq -e '.layers[0].digest=="sha256:797b70c4edf85907fe0a49eb85811256f65fa0f7bf52166b147fd16be2be4662"' "$root/$model"
for digest in $(jq -r '.config.digest, .layers[].digest' "$root/$model"); do
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
    target="$root/blobs/${digest/:/-}"
    if [[ ! -f "$target" ]]; then
        curl --retry 3 -fsSL "$base/blobs/$digest" -o "$target.tmp"
        mv "$target.tmp" "$target"
    fi
    test "$(shasum -a 256 "$target" | cut -d' ' -f1)" = "${digest#sha256:}"
done
