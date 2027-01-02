#!/bin/bash
# Preserve the frozen research and speech engines, not the chat weights.
set -euo pipefail
cd "$(dirname "$0")/.."
label="Ryzomatic Research Pro"
baseline="$PWD/.build/Ryzomatic-0.10.0-Research-Pro-arm64-offline-b28-r48.dmg"
build=$(plutil -extract CFBundleVersion raw Info.plist)
image="$PWD/.build/Ryzomatic-0.10.0-Research-Pro-arm64-apple-first-b$build.dmg"
test ! -e "$image"
current="$PWD/.build/Ryzomatic.app"
codesign --verify --strict "$current"
cmp Info.plist "$current/Contents/Info.plist"
test "$build" = 31
cmp Assets.car "$current/Contents/Resources/Assets.car"
printf '%s  %s\n' fcd5fe723ee4b500083402f1a7ec1dbb07fe97957aa44ec520541e80a0edaf14 "$baseline" | shasum -a 256 -c -
work=$(mktemp -d "$PWD/.build/reader$build.XXXXXX")
mount="$work/image"
stage="$work/stage"
mkdir "$mount" "$stage"
attached=0
cleanup() {
    if [[ "$attached" = 1 ]]; then hdiutil detach "$mount" || return; fi
    rm -rf "$work"
}
trap cleanup EXIT
attach() {
    hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$1"
    attached=1
}
detach() {
    hdiutil detach "$mount"
    attached=0
}
attach "$baseline"
app="$stage/$label.app"
ditto "$current" "$app"
plutil -replace CFBundleName -string "$label" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string net.ryzomatic.reader.pro "$app/Contents/Info.plist"
root="$app/Contents/Resources/Offline"
source="$mount/$label.app/Contents/Resources/Offline"
for asset in paper_tools.py narrate.py citations.py manim_scene.py; do
    cmp "$root/$asset" "$source/$asset"
done
rsync -a --exclude=/models --exclude=/Checksums.json --exclude=/Notice.txt --exclude=/visualize.py \
    --exclude='/Llama-*' --exclude=/Qwen3-License.txt --exclude=/MiniLM-License.txt "$source/" "$root/"
test ! -e "$root/models"
cmp visualize.py "$root/visualize.py"
cp Offline.txt "$root/Notice.txt"
cp Offline.txt "$stage/Read Me.txt"
touch "$root/ResearchPro"
ln -s /Applications "$stage/Applications"
cp "$mount/Example.pdf" "$mount/Revision.pdf" "$mount/Visualization Examples.txt" "$stage/"
ditto "$mount/Evaluation" "$stage/Evaluation"
detach
runtime="$root/Piper/runtime/bin/python"
"$runtime" -IB checkpoint933.py --staged "$root" --edition pro
"$runtime" -IB checksums.py "$root"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
hdiutil create -fs HFS+ -volname "$label" -srcfolder "$stage" -format ULFO "$work/test.dmg"
hdiutil verify -quiet "$work/test.dmg"
attach "$work/test.dmg"
copy="$mount/$label.app"
offline="$copy/Contents/Resources/Offline"
codesign --verify --strict "$copy"
test "$(lipo -archs "$copy/Contents/MacOS/Ryzomatic")" = arm64
cmp "$app/Contents/MacOS/Ryzomatic" "$copy/Contents/MacOS/Ryzomatic"
cmp "$app/Contents/Info.plist" "$copy/Contents/Info.plist"
test ! -e "$offline/models"
cmp visualize.py "$offline/visualize.py"
test -f "$offline/ResearchPro"
test -x "$offline/Ollama/ollama"
test -s "$offline/kokoro-v1.0.onnx"
test -x "$offline/Manim/bin/python"
test -z "$(find "$copy" -type f \( -name '*.gguf' -o -name 'sha256-*' -o -name '*.safetensors' \) -print -quit)"
deny='(version 1)(allow default)(deny network*)'
sandbox-exec -p "$deny" "$offline/Piper/runtime/bin/python" -IB checkpoint933.py --staged "$offline" --edition pro
sandbox-exec -p "$deny" Writer/evaluation/host "$copy/Contents/Resources/Writer/writer.html"
detach
mv -n "$work/test.dmg" "$image"
test ! -e "$work/test.dmg"
(cd .build && shasum -a 256 "$(basename "$image")" | tee "$(basename "$image").sha256")
