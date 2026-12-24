#!/bin/bash
set -eu
root=.build/923/trial
for tag in qwen3:14b qwen3:1.7b gemma3:4b llama3.1:8b; do
    name=${tag%:*}
    version=${tag#*:}
    base=https://registry.ollama.ai/v2/library/$name
    path=manifests/registry.ollama.ai/library/$name/$version
    mkdir -p "$root/blobs" "$root/$(dirname "$path")"
    if [[ -s "$HOME/.ollama/models/$path" ]]; then
        cp "$HOME/.ollama/models/$path" "$root/$path"
    else
        curl --retry 2 -fsSL "$base/manifests/$version" -o "$root/$path"
    fi
    for digest in $(jq -r '.config.digest, .layers[].digest' "$root/$path"); do
        [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
        file="blobs/${digest/:/-}"
        if [[ ! -s "$root/$file" ]]; then
            if [[ -s "$HOME/.ollama/models/$file" ]]; then
                cp -c "$HOME/.ollama/models/$file" "$root/$file"
            else
                curl --retry 2 -fsSL "$base/blobs/$digest" -o "$root/$file.tmp"
                mv "$root/$file.tmp" "$root/$file"
            fi
        fi
        test "$(shasum -a 256 "$root/$file" | cut -d' ' -f1)" = "${digest#sha256:}"
    done
    echo "$tag verified"
done
