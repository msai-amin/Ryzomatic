#!/bin/bash
# Run setup-piper.sh and install llama3.2:1b locally before packaging.
set -euo pipefail
cd "$(dirname "$0")"
test "$(uname -m)" = arm64
mkdir -p .build
archive=.build/ollama-darwin.tgz
if [[ ! -f "$archive" ]]; then
    curl -fLsS https://github.com/ollama/ollama/releases/download/v0.40.25/ollama-darwin.tgz -o "$archive"
fi
test "$(shasum -a 256 "$archive" | cut -d' ' -f1)" = 156f23311c9c6fe4c103f9f8dcbb9333856993d670991ab77205cfe23eadd988
bash build.sh
stage=$(mktemp -d "$PWD/.build/offline.XXXXXX")
app="$stage/Ryzomatic.app"
ditto .build/Ryzomatic.app "$app"
ln -s /Applications "$stage/Applications"
root="$app/Contents/Resources/Offline"
piper="$HOME/Library/Application Support/Ryzomatic/Piper"
runtime="$root/Piper/runtime"
stdlib="$runtime/lib/python3.12"
py=$(dirname "$(dirname "$(realpath "$piper/runtime/bin/python")")")
mkdir -p "$runtime/bin" "$stdlib/site-packages" "$root/Ollama"
cp "$py/bin/python3.12" "$runtime/bin/python"
cp "$py/lib/libpython3.12.dylib" "$runtime/lib/"
rsync -a --exclude=__pycache__ --exclude=site-packages "$py/lib/python3.12/" "$stdlib/"
rsync -a --exclude=__pycache__ --exclude='_virtualenv.*' "$piper/runtime/lib/python3.12/site-packages/" "$stdlib/site-packages/"
cp "$piper"/en_US-lessac-medium.onnx{,.json} "$root/Piper/"
env -i PATH=/usr/bin:/bin "$runtime/bin/python" -I -B -c 'from piper import PiperVoice; import sys; PiperVoice.load(sys.argv[1])' "$root/Piper/en_US-lessac-medium.onnx"
tar xzf "$archive" -C "$root/Ollama"
cp "$(brew --prefix ollama)/LICENSE" "$root/Ollama/LICENSE"
model=manifests/registry.ollama.ai/library/llama3.2/1b
src="$HOME/.ollama/models"
dest="$root/models"
mkdir -p "$dest/blobs" "$dest/$(dirname "$model")"
cp "$src/$model" "$dest/$model"
jq -e '.layers[0].digest=="sha256:74701a8c35f6c8d9a4b91f3f3497643001d63e0c7a84e085bed452548fa88d45"' "$dest/$model"
for digest in $(jq -r '.config.digest, .layers[].digest' "$dest/$model"); do
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
    blob=$(printf '%s' "$digest" | tr : -)
    cp "$src/blobs/$blob" "$dest/blobs/"
    test "$(shasum -a 256 "$dest/blobs/$blob" | cut -d' ' -f1)" = "$(cut -d: -f2 <<< "$digest")"
done
cp "$dest"/blobs/sha256-fcc5a6* "$root/Llama-License.txt"
cp "$dest"/blobs/sha256-a70ff7* "$root/Llama-Use-Policy.txt"
cp Offline.txt "$root/Notice.txt"
cp Offline.txt "$stage/Read Me.txt"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf 'Staged %s\n' "$stage"
hdiutil create -volname "Ryzomatic Offline" -srcfolder "$stage" -fs HFS+ -format UDZO .build/Ryzomatic-0.2.0-arm64-offline.dmg
