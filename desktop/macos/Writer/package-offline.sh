#!/bin/bash
# Build a new offline app or DMG from the pinned RC2 assets, or reproduce RC2 from RC1.
set -euo pipefail
cd "$(dirname "$0")/.."
edition=$1
case "$edition" in
  Research-Pro) variant=pro; id=net.ryzomatic.reader.pro; hash=aa491eb5c6740d24fe00a9ebd16172e0be3081ff7379ba520bbadd5e9817c8ee ;;
  Standard) variant=std; id=net.ryzomatic.reader; hash=5d7d2f4f1bd44c66f0ccb5011d3d74c5388dc6a881e3ae89e37b1efb1ff38802 ;;
  *) exit 2 ;;
esac
label="Ryzomatic $(tr '-' ' ' <<< "$edition")"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
baseline="$PWD/.build/Ryzomatic-$version-$edition-arm64-offline-rc.dmg"
image="$PWD/.build/Ryzomatic-$version-$edition-arm64-offline-rc2.dmg"
sourceBuild=26
mode=${2:-}
case "$mode" in
  --candidate)
    sourceBuild=28
    baseline="$PWD/.build/Apple-first/$label.app"
    output="$PWD/.build/Apple-first/Revision/$label.app"
    revision=1
    while [[ -e "$output" ]]; do
        revision=$((revision+1))
        output="$PWD/.build/Apple-first/Revision-$revision/$label.app"
    done
    test -d "$baseline"
    test ! -e "$output"
    test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' Info.plist)" = 28
    ;;
  --app|--dmg)
    baseline="$image"
    sourceBuild=27
    if [[ "$variant" = pro ]]; then
        hash=4d6dae03d018addec50d3b5e84e3251d646bbac1c8a227debf587795dfe11492
    else
        hash=21e82f6ba4aa58816d6fe278fdf676d99856577838fe6131832f7db36df06fbc
    fi
    test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' Info.plist)" = 28
    if [[ "$mode" = --app ]]; then
        output="$PWD/.build/Apple-first/$label.app"
        test ! -e "$output"
    else
        image="$PWD/.build/Ryzomatic-$version-$edition-arm64-offline-b28.dmg"
        test ! -e "$image"
    fi
    ;;
  '') test ! -e "$image" ;;
  *) exit 2 ;;
esac
if [[ "$mode" != --candidate ]]; then
    printf '%s  %s\n' "$hash" "$baseline" | shasum -a 256 -c -
fi
current="$PWD/.build/Ryzomatic.app"
codesign --verify --strict "$current"
cmp Info.plist "$current/Contents/Info.plist"
test "$(lipo -archs "$current/Contents/MacOS/Ryzomatic")" = arm64
test -s "$current/Contents/Resources/Writer/writer.js"
# A full verification on the writable shadow can cache the entire Pro image.
# Reuse the signed build 28 files, verifying the complete read-only result below.
signed=""
if [[ "$mode" = --dmg && "$variant" = pro ]]; then
    signed="$PWD/.build/Apple-first/$label.app"
    codesign --verify --strict "$signed"
    test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$signed/Contents/Info.plist")" = 28
    test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$signed/Contents/Info.plist")" = "$id"
    cmp "$current/Contents/Resources/Writer/writer.js" "$signed/Contents/Resources/Writer/writer.js"
    "$signed/Contents/Resources/Offline/Piper/runtime/bin/python" -IB checkpoint933.py \
        --staged "$signed/Contents/Resources/Offline" --edition "$variant"
fi
work=$(mktemp -d "$PWD/.build/writer.XXXXXX")
mount="$work/image"
mkdir "$mount"
attached=0
cleanup() {
    if [[ "$attached" = 1 ]]; then hdiutil detach "$mount" || return; fi
    rm -rf "$work"
}
trap cleanup EXIT
attach() {
    hdiutil attach "$1" -readonly -nobrowse -mountpoint "$mount"
    attached=1
}
detach() {
    hdiutil detach "$mount"
    attached=0
}
app="$mount/$label.app"
if [[ "$mode" = --candidate ]]; then
    app="$work/$label.app"
    cp -cR "$baseline" "$app"
elif [[ "$mode" = --app ]]; then
    attach "$baseline"
else
    hdiutil attach "$baseline" -shadow "$work/changes.shadow" -nobrowse -mountpoint "$mount"
    attached=1
    test -f "$work/changes.shadow"
fi
if [[ -z "$signed" ]]; then codesign --verify --strict "$app"; fi
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Contents/Info.plist")" = "$id"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$app/Contents/Info.plist")" = "$sourceBuild"
if [[ "$mode" = --app ]]; then
    ditto "$app" "$work/$label.app"
    detach
    app="$work/$label.app"
fi
root="$app/Contents/Resources/Offline"
for asset in paper_tools.py narrate.py citations.py visualize.py manim_scene.py; do
    cmp "$root/$asset" "$current/Contents/Resources/Offline/$asset"
done
cp "$current/Contents/Info.plist" "$app/Contents/"
cp "$current/Contents/MacOS/Ryzomatic" "$app/Contents/MacOS/"
rsync -a --delete "$current/Contents/Resources/Writer/" "$app/Contents/Resources/Writer/"
plutil -replace CFBundleName -string "$label" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
cp Offline.txt "$root/Notice.txt"
printf '\nEdition: %s\n' "$edition" >> "$root/Notice.txt"
if [[ "$attached" = 1 ]]; then cp "$root/Notice.txt" "$mount/Read Me.txt"; fi
runtime="$root/Piper/runtime/bin/python"
for asset in Ollama/ollama voices-v1.0.bin kokoro-v1.0.onnx Manim/bin/python Paper/pypdf/__init__.py \
    models/manifests/registry.ollama.ai/library/llama3.2/1b models/manifests/registry.ollama.ai/library/all-minilm/22m; do
    test -s "$root/$asset"
done
if [[ "$variant" = pro ]]; then test -s "$root/models/manifests/registry.ollama.ai/library/qwen3/8b"; fi
if [[ -n "$signed" ]]; then
    cmp "$app/Contents/Info.plist" "$signed/Contents/Info.plist"
    cmp "$root/Notice.txt" "$signed/Contents/Resources/Offline/Notice.txt"
    cp "$signed/Contents/MacOS/Ryzomatic" "$app/Contents/MacOS/"
    cp "$signed/Contents/Resources/Offline/Checksums.json" "$root/"
    cp "$signed/Contents/_CodeSignature/CodeResources" "$app/Contents/_CodeSignature/"
else
    "$runtime" -IB checkpoint933.py --staged "$root" --edition "$variant"
    "$runtime" -IB checksums.py "$root"
    codesign --force --sign - "$app"
    codesign --verify --strict "$app"
fi
if [[ "$mode" = --app || "$mode" = --candidate ]]; then
    sandbox-exec -p '(version 1)(allow default)(deny network*)' Writer/evaluation/host \
        "$app/Contents/Resources/Writer/writer.html"
    mkdir -p "$(dirname "$output")"
    test ! -e "$output"
    mv "$app" "$output"
    printf 'Verified %s\n' "$output"
    exit 0
fi
cp "$app/Contents/MacOS/Ryzomatic" "$app/Contents/Info.plist" "$work/"
cmp "$current/Contents/Resources/Writer/writer.js" "$app/Contents/Resources/Writer/writer.js"
detach
hdiutil convert "$baseline" -shadow "$work/changes.shadow" -format ULFO -o "$work/test.dmg"
hdiutil verify -quiet "$work/test.dmg"
attach "$work/test.dmg"
codesign --verify --strict "$mount/$label.app"
# The edition identifier and signature are part of the staged executable.
cmp "$work/Ryzomatic" "$mount/$label.app/Contents/MacOS/Ryzomatic"
cmp "$work/Info.plist" "$mount/$label.app/Contents/Info.plist"
cmp "$mount/Read Me.txt" "$mount/$label.app/Contents/Resources/Offline/Notice.txt"
test "$(lipo -archs "$mount/$label.app/Contents/MacOS/Ryzomatic")" = arm64
for asset in writer.js writer.css writer.html; do
    cmp "Writer/dist/$asset" "$mount/$label.app/Contents/Resources/Writer/$asset"
done
sandbox-exec -p '(version 1)(allow default)(deny network*)' Writer/evaluation/host \
    "$mount/$label.app/Contents/Resources/Writer/writer.html"
detach
test ! -e "$image"
mv "$work/test.dmg" "$image"
shasum -a 256 "$image"
