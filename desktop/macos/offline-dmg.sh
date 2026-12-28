#!/bin/bash
# Run setup-piper.sh and install llama3.2:1b locally before packaging.
set -euo pipefail
cd "$(dirname "$0")"
test "$(uname -m)" = arm64
mkdir -p .build
release=https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0
asset() {
    if [[ ! -f ".build/$1" ]]; then
        curl -fLsS "$release/$1" -o ".build/$1.partial"
        mv ".build/$1.partial" ".build/$1"
    fi
    test "$(shasum -a 256 ".build/$1" | cut -d' ' -f1)" = "$2"
}
asset kokoro-v1.0.onnx 7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5
asset voices-v1.0.bin bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d
archive=.build/ollama-darwin.tgz
if [[ ! -f "$archive" ]]; then
    curl -fLsS https://github.com/ollama/ollama/releases/download/v0.40.25/ollama-darwin.tgz -o "$archive"
fi
test "$(shasum -a 256 "$archive" | cut -d' ' -f1)" = 156f23311c9c6fe4c103f9f8dcbb9333856993d670991ab77205cfe23eadd988
edition=${1:-Standard}
case "$edition" in Standard|Research-Pro) ;; *) exit 2 ;; esac
bash embedding.sh
if [[ "${2:-}" != "--reuse-app" ]]; then bash build.sh; fi
codesign --verify --strict .build/Ryzomatic.app
cmp Info.plist .build/Ryzomatic.app/Contents/Info.plist
for script in visualize.py manim_scene.py paper_tools.py; do
    cmp "$script" ".build/Ryzomatic.app/Contents/Resources/Offline/$script"
done
stage=$(mktemp -d "$PWD/.build/offline.XXXXXX")
label="Ryzomatic ${edition//-/ }"
app="$stage/$label.app"
ditto .build/Ryzomatic.app "$app"
plutil -replace CFBundleName -string "$label" "$app/Contents/Info.plist"
if [[ "$edition" == Research-Pro ]]; then
    plutil -replace CFBundleIdentifier -string net.ryzomatic.reader.pro "$app/Contents/Info.plist"
fi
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
uv pip install --python "$piper/runtime/bin/python" --target .build/kokoro-deps --only-binary :all: kokoro-onnx==0.5.0
rsync -a --exclude=__pycache__ --exclude=/bin .build/kokoro-deps/ "$stdlib/site-packages/"
uv pip install --python "$piper/runtime/bin/python" --target .build/cite-deps \
    citeproc-py==0.13.2 citeproc-py-styles==0.2.0 bibtexparser==1.4.3 rispy==0.10.0 lxml==6.2.1 pyparsing==3.3.4
rsync -a --exclude=__pycache__ --exclude=/bin --exclude=/citeproc_styles/styles .build/cite-deps/ "$stdlib/site-packages/"
mkdir -p "$stdlib/site-packages/citeproc_styles/styles"
cp .build/cite-deps/citeproc_styles/styles/{apa,ieee,chicago-author-date,modern-language-association}.csl "$stdlib/site-packages/citeproc_styles/styles/"
# eSpeak has a short path buffer. The phonemizer resolves this link before use.
loader="$stdlib/site-packages/espeakng_loader"
mv "$loader/espeak-ng-data" "$root/"
ln -s ../../../../../../espeak-ng-data "$loader/espeak-ng-data"
cp .build/kokoro-v1.0.onnx .build/voices-v1.0.bin "$root/"
if [[ ! -s .build/Apache-2.0.txt ]]; then
    curl -fsSL https://www.apache.org/licenses/LICENSE-2.0.txt -o .build/Apache-2.0.txt
fi
cp .build/Apache-2.0.txt "$root/Kokoro-Apache-License.txt"
cp "$piper"/en_US-lessac-medium.onnx{,.json} "$root/Piper/"
env -i PATH=/usr/bin:/bin "$runtime/bin/python" -I -B -c 'from piper import PiperVoice; import sys; PiperVoice.load(sys.argv[1])' "$root/Piper/en_US-lessac-medium.onnx"
tar xzf "$archive" -C "$root/Ollama"
cp "$(brew --prefix ollama)/LICENSE" "$root/Ollama/LICENSE"
copy_model() {
local model="manifests/registry.ollama.ai/library/$1"
src="$HOME/.ollama/models"
dest="$root/models"
mkdir -p "$dest/blobs" "$dest/$(dirname "$model")"
cp "$src/$model" "$dest/$model"
jq -e --arg hash "sha256:$2" '.layers[0].digest==$hash' "$dest/$model"
for digest in $(jq -r '.config.digest, .layers[].digest' "$dest/$model"); do
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
    blob=$(printf '%s' "$digest" | tr : -)
    cp -c "$src/blobs/$blob" "$dest/blobs/" || cp "$src/blobs/$blob" "$dest/blobs/"
    test "$(shasum -a 256 "$dest/blobs/$blob" | cut -d' ' -f1)" = "$(cut -d: -f2 <<< "$digest")"
done
}

copy_model llama3.2/1b 74701a8c35f6c8d9a4b91f3f3497643001d63e0c7a84e085bed452548fa88d45
if [[ "$edition" == Research-Pro ]]; then
    copy_model qwen3/8b a3de86cd1c132c822487ededd47a324c50491393e6565cd14bafa40d0b8e686f
    cp "$dest"/blobs/sha256-d18a5cc71b84* "$root/Qwen3-License.txt"
fi
rsync -a .build/minilm/ "$dest/"
cp "$dest"/blobs/sha256-c71d239df917* "$root/MiniLM-License.txt"
cp "$dest"/blobs/sha256-fcc5a6* "$root/Llama-License.txt"
cp "$dest"/blobs/sha256-a70ff7* "$root/Llama-Use-Policy.txt"
bash ranker.sh "$root" "$piper/runtime/bin/python"
bash verifiers.sh "$root" "$edition"
if [[ -n "${MANIM_BUNDLE:-}" ]]; then
    cp -cR "$MANIM_BUNDLE" "$root/Manim"
else
    bash bundle-manim.sh "$root"
fi
"$root/Manim/bin/python" -IB check_manim_links.py "$root/Manim"
uv pip install --python "$root/Manim/bin/python" --target "$root/Paper" --only-binary :all: \
    --no-deps --link-mode=copy pypdf==7.4.2
"$root/Manim/bin/python" -IB -c 'import sys; sys.path.insert(0,sys.argv[1]); import pypdf; assert pypdf.__version__=="7.4.2"' "$root/Paper"
bash build-paper-checks.sh --samples
cp .build/930/Example.pdf .build/930/Revision.pdf "$stage/"
env -i HOME="$stage" PATH=/usr/bin:/bin "$root/Manim/bin/python" -IB test_visualize.py
cp "Visualization Examples.txt" "$stage/"
cp Offline.txt "$root/Notice.txt"
printf '\nEdition: %s\n' "$edition" >> "$root/Notice.txt"
cp "$root/Notice.txt" "$stage/Read Me.txt"
variant=std
if [[ "$edition" == Research-Pro ]]; then variant=pro; fi
mkdir -p "$stage/Evaluation"
cp TESTING-928.md "results928d-$variant.csv" intervals928d.csv claims927.csv "trials927-$variant.csv" "science927-$variant.csv" "controls927-$variant.csv" "confidence927-$variant.json" \
   "results927-$variant.csv" intervals927.csv reliability927.html "$stage/Evaluation/"
cp Evaluation933.txt "$stage/Evaluation/Read Me.txt"
cp "results933-$variant.csv" "science933-$variant.csv" "span933-$variant.json" "$stage/Evaluation/"
cmp "$root/Verifier/span933.json" "$stage/Evaluation/span933-$variant.json"
cp "results932-$variant.csv" "science932-$variant.csv" "span932-$variant.json" "$stage/Evaluation/"
cmp "$root/Verifier/span932.json" "$stage/Evaluation/span932-$variant.json"
cp "results931-$variant.csv" "science931-$variant.csv" "span931-$variant.json" "$stage/Evaluation/"
cmp "$root/Verifier/span931.json" "$stage/Evaluation/span931-$variant.json"
test -s "$root/Verifier/secondary/model.onnx"
(cd "$stage/Evaluation" && shasum -a 256 -- *.csv *.json > SHA256SUMS)
for asset in Paper/pypdf/__init__.py paper_tools.py Manim/bin/python visualize.py manim_scene.py Ollama/ollama Piper/runtime/bin/python kokoro-v1.0.onnx voices-v1.0.bin narrate.py MiniLM-License.txt models/manifests/registry.ollama.ai/library/all-minilm/22m; do
    test -s "$root/$asset"
done
"$runtime/bin/python" -IB checkpoint933.py --staged "$root" --edition "$variant"
"$runtime/bin/python" -I -B checksums.py "$root"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf 'Staged %s\n' "$stage"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
hdiutil create -volname "$label" -srcfolder "$stage" -fs HFS+ -format ULFO ".build/Ryzomatic-$version-$edition-arm64-offline-rc.dmg"
