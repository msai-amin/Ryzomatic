#!/bin/bash
# Check that menus follow the app's theme. Pass a folder to save screenshots.
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/.build/ThemeCheck.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
swiftc DocumentMenu.swift Theme.swift ThemeCheck.swift -o "$app/MacOS/Ryzomatic"
cp Info.plist "$app/"
plutil -replace CFBundleIdentifier -string net.ryzomatic.themecheck "$app/Info.plist"
cp Assets.car "$app/Resources/"
codesign --force --sign - "$PWD/.build/ThemeCheck.app"
"$app/MacOS/Ryzomatic" "$@"
