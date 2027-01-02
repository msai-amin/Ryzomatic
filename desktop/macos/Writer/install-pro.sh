#!/bin/bash
# Build, test, package and install Research Pro on this Mac. The library is not
# touched, and the replaced app is kept in .build/Previous.
set -euo pipefail
cd "$(dirname "$0")/.."
label="Ryzomatic Research Pro"
build=$(plutil -extract CFBundleVersion raw Info.plist)
image=".build/Ryzomatic-0.10.0-Research-Pro-arm64-apple-first-b$build.dmg"
target="/Applications/$label.app"
free=$(df -g . | awk 'NR==2 {print $4}')
if [[ ! -f "$image" ]]; then
    if (( free < 10 )); then echo "Needs 10 GB free, this Mac has $free GB."; exit 1; fi
    bash build.sh
    bash check-theme.sh
    bash Writer/test.sh
    bash Writer/package-local.sh
fi
(cd .build && shasum -a 256 -c "$(basename "$image").sha256")
if pgrep -f "/Ryzomatic[^/]*\.app/Contents/MacOS/Ryzomatic" >/dev/null; then
    echo "Ryzomatic is open. Quit it, then run this again. The finished build is kept."
    exit 1
fi
mount=$(mktemp -d)
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "$image" >/dev/null
trap 'hdiutil detach "$mount" >/dev/null' EXIT
staged="/Applications/.$label.$build.app"
rm -rf "$staged"
ditto "$mount/$label.app" "$staged"
codesign --verify --strict "$staged"
if [[ -e "$target" ]]; then
    mkdir -p .build/Previous
    old=$(plutil -extract CFBundleVersion raw "$target/Contents/Info.plist")
    mv "$target" ".build/Previous/$label b$old $(date +%Y%m%d-%H%M%S).app"
fi
mv "$staged" "$target"
open "$target"
echo "DONE: $label build $build is installed and open."
