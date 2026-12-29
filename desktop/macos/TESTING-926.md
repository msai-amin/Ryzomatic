# 0.9.2.6 local verification

Run from desktop/macos on Apple Silicon. Never point these test runners at a live library.
All generated binaries, copies of apps and working data below are under .build/926.
Use the previous ACCEPTANCE-0.9.2.3.md setup for local benchmark archives and model
assets. Keep historical 923-925 policy files, profiles and weights. The 926 runner uses the same pinned model weights.

## Model evaluation

1. Retain local benchmark folders 921 through 925, including the 925 generator
   predictions and SQuAD v2 dev-v2.0.json. Place the same archive under
   .build/926/data/. Run `python3 freeze923.py --926` to check 8,100 excluded
   and 3,000 selected IDs. The checked-in questions926.json is authoritative.
2. Use a bundled Piper/runtime/bin/python with -IB. Model directories are
   .build/921 (standard) and .build/922/proModels (Pro). Run test925.py,
   test926.py and claims926.py. For each edition std and pro run
   `cache926.py std`, `fit926.py std`, `scholar926.py std`,
   `measure.py .build/921 science std --926` and `stress926.py std`,
   substituting pro in the second pass. Use the committed profiles to reproduce
   release scores. Do not retune with final results. Training scripts overwrite
   profiles; keep experimental runs in a separate worktree.
3. Build Evaluation.swift with the core sources below, linking Offline beside
   the executable to the Pro app's Contents/Resources/Offline directory. Run
   `.build/926/eval .build/926/data --926` for proposals, then repeat with
   `--retrieval` for ranks. Use an empty experiment directory for new proposals;
   the runner resumes saved predictions. Do not mix weights or versions.
   Copy data/frozen/retrieval.json to retrieval926.json after all 1,500 ranks.
   For each edition run paired926.py then score926.py with the edition argument.
   Use `python3 charts926.py` and `python3 intervals926.py` to summarize.
   Keep predictions, proof text and the source archives out of distribution.
4. Copy the same 100 papers as .build/925/papers into .build/926/papers.
   The existing review925.json and review925.py identify the original files.
   Supply 198 distinct human-reviewed questions with verbatim answers, quotes
   and 1-based pages. Mark reviewed only after checking against the paper.
   `python3 review925.py` should exit nonzero until complete. Two fixed
   reference questions are already in Acceptance.swift.

## Local tests

Build with `swiftc -O <core> <entry> -o .build/926/<binary>`. Core files:

    PageLayout.swift BM25.swift Verification.swift Citations.swift Workspace.swift
    Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift
    Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift
    Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift
    Narration.swift Research.swift

Entries are Evaluation.swift (eval), Recovery924.swift (recovery) and
Acceptance.swift plus Smoke.swift (suite). Run recovery, suite --acceptance and
suite --index-corpus. Run suite --endurance for the stress test. Use fresh isolated directories for each edition.
Run the two offline-dmg.sh commands from the README, stage app copies under
installed/ and link their respective Offline resources beside stdtest/smoke
and protest/smoke (copies of suite). Run `python3 release926.py std offline`
and repeat for pro sequentially. Add --reviewed only after completing the review.

Compile LaunchCheck.swift as launch and external. Compile the build.sh app
sources with NativeQuitProbe.swift and -D NATIVE_QUIT_TEST as a separate
instrumented app executable for disposable copies in native/ and work/ only.
Never include that flag in a distribution build. Run release926.py with the
edition and launch, work, external or pairs. The first two use instrumentation;
external and pairs target the unmodified staged app. The pairs runner
checks ten first/repeat homes with two seconds to settle before quit. The launcher uses a temporary home,
blocks outbound network access except loopback and denies writes to the live library.
Do not interpret simultaneous, fresh-home app launches as idle cold-start results.

Run `python3 lifecycle926.py` after both launch series, then
`python3 release926.py` for local gating. Missing evidence blocks promotion.
Results are engineering diagnostics, not notarization or an independent audit.
Verify each DMG with hdiutil attach -verify -readonly and each mounted app with
codesign --verify --strict. Match the staged executable, Info.plist and
_CodeSignature/CodeResources before ejecting.
