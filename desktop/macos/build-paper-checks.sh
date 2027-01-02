#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/930
core=(PageLayout.swift PaperLayout.swift BM25.swift Verification.swift StudyScope.swift Citations.swift Workspace.swift Models.swift Knowledge.swift
      Integrity.swift Academic.swift Ranking.swift Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift
      Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift
      Narration.swift Research.swift Visualization.swift PaperTools.swift)
compile() {
    local name="$1"
    shift
    swiftc -j 8 -target arm64-apple-macosx14.0 "${core[@]}" "$@" -o ".build/930/$name"
}
mkdir -p .build/930/p1-eval
swiftc -O experiments/p1-ocr/RawReader.swift -o .build/930/p1-eval/raw-reader
swiftc -O experiments/p1-ocr/ReadBands.swift -o .build/930/p1-eval/read-bands
compile paper PaperDesk.swift experiments/p1-ocr/{VerifiedStream,MarkerReview,ViewerCitation,RawAudit}.swift PaperCheck.swift
.build/930/paper --fixtures
if [[ "${1:-}" != "--samples" ]]; then
    compile visual VisualizeView.swift VisualizationCheck.swift
    compile suite -O Acceptance.swift Smoke.swift
    mkdir -p .build/933
    compile probe Probe933.swift
    cp .build/930/probe .build/933/probe
    swiftc LaunchCheck.swift -o .build/930/launch
fi
