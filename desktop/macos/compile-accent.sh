#!/bin/bash
# Regenerate Assets.car after changing Accent.xcassets. Needs full Xcode.
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun actool Accent.xcassets --compile "$work" --platform macosx --minimum-deployment-target 14.0 \
    --accent-color AccentColor --output-partial-info-plist "$work/accent.plist"
test -s "$work/Assets.car"
cp "$work/Assets.car" Assets.car
