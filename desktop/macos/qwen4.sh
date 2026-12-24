#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root=.build/921/model
base=https://registry.ollama.ai/v2/library/qwen3
manifest="$root/manifests/registry.ollama.ai/library/qwen3/4b"
mkdir -p "$root/blobs" "$(dirname "$manifest")"
if [[ ! -s "$manifest" ]]; then
    curl -fsSL --retry 3 "$base/manifests/4b" -o "$manifest.tmp"
    mv "$manifest.tmp" "$manifest"
fi
jq -e '.layers[0].digest=="sha256:3e4cb14174460404e7a233e531675303b2fbf7749c02f91864fe311ab6344e4f"' "$manifest"
for digest in $(jq -r '.config.digest, .layers[].digest' "$manifest"); do
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
    file="$root/blobs/${digest/:/-}"
    if [[ ! -s "$file" ]]; then
        curl -fsSL --retry 3 "$base/blobs/$digest" -o "$file.tmp"
        mv "$file.tmp" "$file"
    fi
    test "$(shasum -a 256 "$file" | cut -d' ' -f1)" = "${digest#sha256:}"
done
