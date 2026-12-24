# Reproducing macOS 0.9.2.7

Work in desktop/macos on Apple Silicon with a separate worktree and disposable
test libraries. Do not run the two editions against the same library. The
private archives, model files, app copies, logs and review material are not
committed. See [previous setup](TESTING-926.md) for historical inputs and
[README](README.md) for offline model requirements. Use a clean .build/927
for an independent rerun. Running the scripts can replace results.

## Scoring

1. Retain .build/921 through .build/926, including 921/data archives, the
   924 and 925 frozen local predictions, 926/dev-{std,pro}.jsonl, 926/data
   paired JSONL and frozen proposals, and both original reader models. Place
   dev-v2.0.json under .build/927/data and the same 100 PDFs under .build/927/papers.
   Use the checked-in questions926.json (SHA-256
   `4bfb7955876d62216b7697fbf24f8756565166780898e15dcf8bef84f4c6cb6c`).
2. Use a bundled Piper/runtime/bin/python with -IB for model scripts.
   Run test925.py, test926.py and test927.py. For evaluation use the checked-in
   profiles. Only for training in a separate worktree run claims927.py, then
   scholar927.py and fit927.py with the edition argument. Do not fit on regression
   or independent labels. General and numeric profiles use historical 925
   article groups; scientific QA uses QASPER and SciQ training subsets.
   SciFact training excludes development citation and evidence document IDs.
3. Run these commands for std and then pro, replacing PY with the bundled
   interpreter. Scores use cached proposals, not a new generative run.

       PY -IB score927.py std
       PY -IB measure.py .build/921 science std --927
       PY -IB stress927.py std
       PY -IB coverage927.py std

4. Build eval below. For retrieval run
   `.build/927/eval .build/927/data --926 --retrieval`. Check all 1,500 ranks,
   then copy .build/927/data/frozen/retrieval.json to retrieval927.json.
   For the optional 14B trial, stage the complete local qwen3:14b manifest and
   its referenced blobs alongside the two installed models in the isolated
   .build/927/data/Server/pro-a3de86cd1c13 model directory.
   Run `.build/927/eval .build/927/data --925 --shortlist qwen3:14b`.
   Do not mix checkpoints or versions. Run trials927.py std and trials927.py pro
   with the bundled interpreter while the model manifests are present. This
   compares only article groups 0 and 1 modulo 5 against cached 1B and 8B
   proposals. Run python3 charts927.py and python3 intervals927.py.

## Swift tests and packaging

Use `swiftc -O <core> <entry> -o .build/927/<binary>`. Core sources:

    PageLayout.swift BM25.swift Verification.swift Citations.swift Workspace.swift
    Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift
    Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift
    Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift
    Narration.swift Research.swift

Entries: Evaluation.swift (eval), Recovery924.swift (recovery), Acceptance.swift
plus Smoke.swift (suite). Place a link named Offline next to the executables,
pointing to the Pro offline resources. Run recovery, suite --acceptance,
suite --index-corpus and suite --endurance. Start from an empty PaperLibrary
when changing PDFs. Keep corpus, cache and model inputs local.

Build the two editions **sequentially**, since they share a build directory:

    bash offline-dmg.sh Standard
    bash offline-dmg.sh Research-Pro

Mount each DMG with hdiutil attach -verify -readonly -nobrowse. Run
`codesign --verify --strict --architecture arm64` on the app and
`shasum -a 256 -c SHA256SUMS` inside Evaluation. Copy the apps to
.build/927/installed/ with their original names. Compare Info.plist,
MacOS/Ryzomatic and _CodeSignature/CodeResources under Contents with the
mounted copies. Eject them. Record the SHA-256 of each final DMG.

Copy suite to stdtest/smoke and protest/smoke under .build/927. Link Offline
beside each smoke executable to its matching app's Contents/Resources/Offline.
Run `python3 -B release927.py std offline`, then repeat for pro. The sandbox
allows loopback and Unix sockets, blocks external connections and tests the
staged resources. This is not a full GUI workflow test.

## Lifecycle

Compile LaunchCheck.swift as launch and populated under .build/927. Build
instrumented binaries from the same sources as build.sh, adding
NativeQuitProbe.swift and -D NATIVE_QUIT_TEST, **only for disposable copies**
in native/ and work/. Re-sign disposable copies after replacing their binary.
Do not instrument installed/ or the DMGs. No probes should use a live library.

Run `python3 -B release927.py std MODE` with each mode below and repeat for pro.
Preserve logs between runs. The launcher isolates the app home and blocks
writes to the live library. Use a logged-in Mac with a visible screen.

- pilot: 16 instrumented cycles. launch: 500 cycles across four menu routes.
- work: one instrumented quit per workload. This mode alone allows 90 s for
  startup so the test can reach each workload. It does not certify startup.
- external: two signed app launches. pairs: ten first and repeat home pairs.
  library: three independent signed runs with 1,000 IDs and note strings each.
- Run python3 lifecycle927.py on the two 500-cycle logs. Physical Dock, wake,
  OS-cold starts and signed workload checks need separate observed runs. Do not
  substitute menu or fresh-home results. Missing evidence must block promotion.

## Independent acceptance

Run `python3 -B benchmark927.py --prepare` to create the ungraded PDF queue
without overwriting existing labels. Keep id, file and sha256 unchanged. Enter
five unique questions per paper with a one-based PDF page, a literal quote
and an answer inside it. A human must check each item before setting reviewed
to true. Run `python3 -B benchmark927.py --pdf`. The Swift runner checks
source digest, quote, page, answer and the returned highlight.

In .build/927/review supply development-sha256.txt (one complete development
document SHA-256 per line) and independent.jsonl with exactly 9,500 distinct
reviewed questions. Each row contains a unique id, task, question, reviewed
(true), sources (one to ten objects with text up to 1,800 characters and
document set to the full document SHA-256) and answers (literal alternatives).
Exclude development documents and previously used questions. The custodian
must check provenance and near duplicates; automatic overlap checks alone
cannot establish independence.

| task | count | reference |
| --- | ---: | --- |
| answerable | 2,500 | literal |
| unanswerable | 2,000 | empty list |
| false-premise | 1,500 | empty list |
| claim | 1,000 | one source; entailment, neutral or contradiction |
| science | 1,000 | literal |
| numeric | 750 | literal |
| multi | 750 | literal, at least two distinct source documents |

Run `python3 -B benchmark927.py` to validate and lock the three inputs.
Run `python3 -B release927.py std offline --independent` and repeat for pro.
These runs replace the corresponding offline logs. Do not run unreviewed
smoke tests over them. No gold answers are sent to the model.

Finally run `python3 -B release927.py`. A nonzero result blocks promotion.
See [the current report](ACCEPTANCE-0.9.2.7.md) for observed passes, failures
and missing measurements.
