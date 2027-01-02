#!/bin/bash
# Run against the same editor resources that build.sh signed into the app.
set -euo pipefail
cd "$(dirname "$0")/.."
editor=".build/Ryzomatic.app/Contents/Resources/Writer/writer.html"
test -s "$editor"
mkdir -p Writer/evaluation
swiftc WriterHost.swift Writer/HostTest.swift -o Writer/evaluation/host
swiftc DocumentMenu.swift Writer/MenuTest.swift -o Writer/evaluation/menu
swiftc -j 6 -target arm64-apple-macosx14.0 \
    PageLayout.swift PaperLayout.swift BM25.swift Verification.swift StudyScope.swift Citations.swift Workspace.swift \
    Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift Maintenance.swift \
    GraphTools.swift Extraction.swift Discussion.swift Lab.swift Project.swift Intelligence.swift \
    Review.swift Local.swift Audiobook.swift Narration.swift Research.swift Visualization.swift \
    PaperTools.swift DesktopAI.swift WriterSupport.swift Writer/ProjectTest.swift -o Writer/evaluation/projects
policy='(version 1)(allow default)(deny network*)'
sandbox-exec -p "$policy" Writer/evaluation/projects
sandbox-exec -p "$policy" Writer/evaluation/menu
work=$(mktemp -d "$PWD/Writer/evaluation/check.XXXXXX")
trap 'rm -rf "$work"' EXIT
export WRITER_WORD_FIXTURE="$work/Combined.docx"
(
    cd Writer
    node acceptance.mjs "../$editor" --dense
)
sandbox-exec -p "$policy" Writer/evaluation/host "$editor" "$WRITER_WORD_FIXTURE"
# The app finds the editor through its bundle, which once opened a blank page.
bundle="$work/WriterCheck.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources"
cp Writer/evaluation/host "$bundle/MacOS/Ryzomatic"
cp Info.plist "$bundle/"
plutil -replace CFBundleIdentifier -string net.ryzomatic.writercheck "$bundle/Info.plist"
rsync -a "$(dirname "$editor")/" "$bundle/Resources/Writer/"
"$bundle/MacOS/Ryzomatic" --bundle
