#!/bin/bash
# Repackage the frozen Pro app, not the original build 28 binary used by --dmg.
set -euo pipefail
cd "$(dirname "$0")/.."
label="Ryzomatic Research Pro"
sourceApp="$PWD/.build/Apple-first/Revision-48/$label.app"
image="$PWD/.build/Ryzomatic-0.10.0-Research-Pro-arm64-offline-b28-r48.dmg"
samples=${1:?Supply the directory containing the original Example.pdf and Revision.pdf}
scratch=${2:-"$PWD/.build"}
test ! -e "$image"
test -x Writer/evaluation/host

pin() { printf '%s  %s\n' "$1" "$2" | shasum -a 256 -c -; }
check() {
    local app="$1" contents="$1/Contents" key
    codesign --verify --strict "$app"
    test "$(lipo -archs "$contents/MacOS/Ryzomatic")" = arm64
    test "$(plutil -extract CFBundleIdentifier raw "$contents/Info.plist")" = net.ryzomatic.reader.pro
    test "$(plutil -extract CFBundleShortVersionString raw "$contents/Info.plist")" = 0.10.0
    test "$(plutil -extract CFBundleVersion raw "$contents/Info.plist")" = 28
    pin 746d41ff01aa9260725b46200dd3b400f6c0e9dafe6d22181b1f2f49a4562287 "$contents/MacOS/Ryzomatic"
    pin 2f45c509f1831640626dab172f40501a4217aea2813b243a3bf1bb4f9b3f786e "$contents/_CodeSignature/CodeResources"
    pin 6a3597d2be0443e7fb203b0b2b0fba34c17124ce687ad26ed2c7d14892efda9e "$contents/Resources/Offline/Checksums.json"
    for key in writer.js writer.html writer.css; do
        cmp "Writer/dist/$key" "$contents/Resources/Writer/$key"
    done
}
check "$sourceApp"
pin dd64a41291ce2fd297b3b7b2e930331efe5d2f96b5aee48e0c5a826a8fca7661 "$samples/Example.pdf"
pin 2a834afcbaf9143db9726778dc8b231165e7f8cc7e8f6eb95e50a5e44b67de08 "$samples/Revision.pdf"

# Use an APFS clone for staging and allow independent scratch storage for the
# uncompressed intermediate. Never rewrite or detach a previous release.
work=$(mktemp -d "$PWD/.build/r48.XXXXXX")
temp=""
stage="$work/stage"
mount="$work/check"
attached=0
cleanup() {
    if [[ "$attached" = 1 ]]; then hdiutil detach "$mount" || return; fi
    if [[ -n "$temp" ]]; then rm -rf "$temp"; fi
    rm -rf "$work"
}
trap cleanup EXIT
temp=$(mktemp -d "$scratch/image.XXXXXX")
mkdir -p "$stage/Evaluation" "$mount"
cp -cR "$sourceApp" "$stage/"
ln -s /Applications "$stage/Applications"
cp "$samples/Example.pdf" "$samples/Revision.pdf" "Visualization Examples.txt" "$stage/"
cp TESTING-928.md results928d-pro.csv intervals928d.csv claims927.csv trials927-pro.csv \
   science927-pro.csv controls927-pro.csv confidence927-pro.json results927-pro.csv \
   intervals927.csv reliability927.html {results,science}93{1,2,3}-pro.csv "$stage/Evaluation/"
for version in 931 932 933; do
    cp "$sourceApp/Contents/Resources/Offline/Verifier/span$version.json" "$stage/Evaluation/span$version-pro.json"
done
cp Evaluation933.txt "$stage/Evaluation/Read Me.txt"
export LC_ALL=C
(cd "$stage/Evaluation" && shasum -a 256 -- *.csv *.json > SHA256SUMS)
pin 511a04fa769d4498786699b6779f75d20d0ed9e83a6b249a0430df82d74cf5b1 "$stage/Evaluation/SHA256SUMS"
{
    printf '%s\n' 'Ryzomatic Research Pro 0.10.0 | Apple Silicon | build 28, revision 48' \
        'Local test candidate. Ad-hoc signed, not notarized. Back up your library before testing.' \
        'M7 scientific comparison verification is experimental. Check each claim against its source.' \
        'The Evaluation folder describes earlier versions, not Writer or M7 accuracy.' \
        'Live Microsoft Word and Zotero plug-in compatibility is not certified.' ''
    cat "$sourceApp/Contents/Resources/Offline/Notice.txt"
} > "$stage/Read Me.txt"
hdiutil create -fs HFS+ -volname "$label" -format UDRW -size 9600m -srcfolder "$stage" "$temp/raw.dmg"
hdiutil convert "$temp/raw.dmg" -format ULFO -o "$work/test.dmg"
rm "$temp/raw.dmg"
hdiutil verify -quiet "$work/test.dmg"
hdiutil attach "$work/test.dmg" -readonly -nobrowse -mountpoint "$mount"
attached=1
app="$mount/$label.app"
check "$app"
cmp "$stage/Read Me.txt" "$mount/Read Me.txt"
test "$(readlink "$mount/Applications")" = /Applications
(cd "$mount/Evaluation" && shasum -a 256 -c SHA256SUMS)
root="$app/Contents/Resources/Offline"
deny='(version 1)(allow default)(deny network*)'
sandbox-exec -p "$deny" "$root/Piper/runtime/bin/python" -IB checkpoint933.py --staged "$root" --edition pro
sandbox-exec -p "$deny" Writer/evaluation/host "$app/Contents/Resources/Writer/writer.html"
hdiutil detach "$mount"
attached=0
test ! -e "$image"
mv -n "$work/test.dmg" "$image"
test ! -e "$work/test.dmg"
shasum -a 256 "$image"
