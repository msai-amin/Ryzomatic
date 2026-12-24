# 0.9.2.8 offline visualization preview

Both local arm64 images passed the checks below on Apple Silicon, macOS
26.6.2. The apps are ad-hoc signed, not notarized. This is a visualization
preview, not acceptance of the [academic milestones](TESTING-928.md).
The deployment target is macOS 14; other OS versions were not run.

SHA-256 of the verified disk images:

```text
d8d99dfa41aef90fd51c086bb8be22d485bf11ea6d56063511882acaaec81ff2  Ryzomatic-0.9.2.8-Standard-arm64-offline-preview.dmg
adf080b35ae33a285613a8cf419c5e7ba6ab13a2368f329425462bfa194a7695  Ryzomatic-0.9.2.8-Research-Pro-arm64-offline-preview.dmg
```

## What passed in both editions

- Disk image verification, strict app signature verification, arm64 app check
  and inspection of 266 Manim native binaries for arm64, minimum OS and
  library paths. The mounted visualization scripts matched this source.
- Native test harness using the read-only mounted resources with a fresh
  home, empty inherited environment, system-only PATH and a sandbox denying
  network, Homebrew, third-party Python, personal Manim, uv and library data.
  A socket probe verified the network denial.
- All seven parser and sampler tests. PDFKit import of the included text
  located four formulas, including one split after a superscript. A PDF
  selection, rasterized sine formula through Vision OCR, slope, signed
  integral, term counts, native preview and cancellation all passed.
- Curve (`1/x`), Tangent (`x^3 - 6x`) and Signed area (`sin(x)`) each
  produced a 7.334-second silent 1280 x 720 MP4. AVFoundation confirmed
  playability and different frames at 1 and 6 seconds. The harness wrote
  each movie to disk without invoking the system save dialog.
- Additional local SwiftUI smoke test with the mounted runtimes: moved
  the slider, played and paused the plot, switched among all four modes,
  cancelled an in-progress render, rendered again, observed AVPlayer
  advancing, and returned to the plot. This exercised the visualization
  sheet, not a full installation or Gatekeeper launch on another Mac.

## Reproduce

Run from `desktop/macos`. Build hosts need the existing offline model,
speech and Swift toolchain prerequisites, `uv` with managed CPython 3.12,
`pkg-config` and access to uncached sources. End users need none of these.
The Manim runtime is separate from Piper. The build pins Python packages
and compiles Pixman, Cairo and Pycairo from checksum-verified sources.

```sh
bash offline-dmg.sh Standard
bash offline-dmg.sh Research-Pro
```

To share a freshly built runtime, run `bash bundle-manim.sh .build/portable`
once with an empty destination, then set
`export MANIM_BUNDLE="$PWD/.build/portable/Manim"` before packaging.

Build the native check once, then verify and mount each image read-only
from a logged-in macOS desktop session. The test script prints the directory
containing the preview and three movies under its `.build` subdirectory.

```sh
mkdir -p .build/viz-tests
swiftc -j 6 -target arm64-apple-macosx14.0 \
    PageLayout.swift BM25.swift Verification.swift Citations.swift Workspace.swift \
    Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift \
    Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift \
    Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift \
    Narration.swift Research.swift Visualization.swift VisualizeView.swift \
    VisualizationCheck.swift -o .build/viz-tests/check

for edition in Standard Research-Pro; do
    dmg=".build/Ryzomatic-0.9.2.8-$edition-arm64-offline-preview.dmg"
    hdiutil verify "$dmg" || exit 1
    mount=$(mktemp -d /private/tmp/Ryzomatic-Preview.XXXXXX) || exit 1
    hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$dmg" || exit 1
    result=0
    bash test-visual-bundle.sh "$mount/Ryzomatic ${edition//-/ }.app" .build/viz-tests/check || result=$?
    hdiutil detach "$mount" || exit 1
    if [ "$result" -ne 0 ]; then exit "$result"; fi
done
```

For a manual UI pass, open `Visualization Examples.txt` from the disk
image in the installed edition. Use Command-Option-V, try each tab and
change the range. In a graph tab, cancel and restart Render with Manim,
choose Save MP4 and open the saved clip. Quit before testing the other
edition; they share the same library.
