#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/.build/Ryzomatic.app"
icons="$PWD/.build/AppIcon.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
swiftc -target "$(uname -m)-apple-macosx14.0" -O Integrity.swift Screening.swift Academic.swift PageLayout.swift PaperLayout.swift PaperTools.swift PaperDesk.swift BM25.swift Verification.swift Reliability.swift Ranking.swift Maintenance.swift CareView.swift Lab.swift ResearchLab.swift GraphTools.swift Discussion.swift Extraction.swift Project.swift Intelligence.swift ProjectsView.swift Review.swift ReviewStudio.swift Local.swift Models.swift ModelManager.swift Knowledge.swift NetworkView.swift Workspace.swift Citations.swift ReferenceManager.swift LibraryPane.swift ResearchViews.swift Narration.swift Audiobook.swift ReadingTools.swift Listening.swift Research.swift Explore.swift Visualization.swift VisualizeView.swift Reader.swift -o "$app/Contents/MacOS/Ryzomatic"
mkdir -p "$app/Contents/Resources/Offline"
cp narrate.py citations.py visualize.py manim_scene.py paper_tools.py "$app/Contents/Resources/Offline/"
cp Info.plist "$app/Contents/"
sips -p 640 640 --padColor FFFFFF ../../public/logo-512.png --out .build/base.png >/dev/null
for size in 16 32 128 256 512; do
    sips -Z "$size" .build/base.png --out "$icons/icon_$size""x$size.png" >/dev/null
    sips -Z "$((size * 2))" .build/base.png --out "$icons/icon_$size""x$size@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf 'Built %s\n' "$app"
