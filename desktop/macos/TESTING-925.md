# 0.9.2.5 local verification

Run from desktop/macos on Apple Silicon. Never point these test runners at a live library.
All generated binaries, copies of apps and working data below are under .build/925.
Use the previous ACCEPTANCE-0.9.2.3.md setup for local benchmark archives and model
assets. The original 924 comparison needs its checked-in CSVs, confidence profiles and
policy files. The 925 runner uses the same pinned model weights.

## Model evaluation

1. Place SQuAD dev-v2.0.json under data/ in the build directory. Keep historical
   directories 921, 922, 923 and 924. Verify `python3 freeze923.py --925`.
   The checked-in IDs are authoritative. Do not regenerate them to chase a target.
2. Build Evaluation.swift with the core sources below. Beside the executable,
   link Offline to a copy of Pro's Contents/Resources/Offline. Run
   `.build/925/eval .build/925/data --925` and separately the same command with
   `--retrieval`. Verify 1,500 ranks, then copy data/frozen/retrieval.json to
   retrieval925.json. Keep model proposals local. Remove stale proposals before a
   new experiment, never combine different generator versions.
3. Use the bundled Piper/runtime/bin/python with `-IB` for test925.py,
   calibrate925.py, trials925.py and each of the following for std and pro:
   `score923.py std --925`, `measure.py .build/921 science std --925`,
   `stress925.py std`. The trial consumes cached predictions from .build/923/data/trial.
   Train and select calibration only on historical rows. Do not adjust after examining
   the new answers. Run `python3 charts925.py` after both CSVs finish.
4. Use the 100 PDFs from the 924 corpus, copied into .build/925/papers.
   Check the hashes in review925.json. The blank entries must be completed by
   human reviewers. Record the literal answer, supporting passage, question and
   physical PDF page (first page is 1); set reviewed to true only after verification.
   `python3 review925.py` intentionally exits nonzero for missing labels.
   Do not distribute protected PDF contents with the app.

## Local tests

Build with `swiftc -O <core> <entry> -o .build/925/<binary>`. Core files:

    PageLayout.swift BM25.swift Verification.swift Citations.swift Workspace.swift
    Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift
    Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift
    Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift
    Narration.swift Research.swift

Entries are Evaluation.swift (eval), Recovery924.swift (recovery) and
Acceptance.swift plus Smoke.swift (suite). Run recovery, suite --acceptance and
suite --index-corpus. Use fresh isolated directories for each edition.
Run the two offline-dmg.sh commands from the README, stage app copies under
installed/ and link their respective Offline resources beside stdtest/smoke
and protest/smoke (copies of suite). Run `python3 release925.py std offline`
and repeat for pro sequentially. Add --reviewed only after completing the review.

Compile LaunchCheck.swift as launch and external. Compile the build.sh app
sources with NativeQuitProbe.swift and -D NATIVE_QUIT_TEST as a separate
instrumented app executable for disposable copies in native/ and work/ only.
Never include that flag in a distribution build. Run release925.py with the
edition and launch, work or external. The first two use instrumentation;
external targets the actual staged app. The launcher uses a temporary home,
blocks outbound network access except loopback and denies writes to the live library.
Do not interpret simultaneous, fresh-home app launches as idle cold-start results.

Run `python3 release925.py` for local gating. Missing evidence blocks promotion.
Results are engineering diagnostics, not notarization or an independent audit.
Verify each DMG with hdiutil attach -verify -readonly and each mounted app with
codesign --verify --strict. Match the staged executable, Info.plist and
_CodeSignature/CodeResources before ejecting.
