# Ryzomatic Desktop 0.10.0: Research Pro, build 28 revision 48

**Local test candidate only.** The feature freeze is the existing signed
revision 48 executable, not the original build 28 binary. No application,
model, threshold, P1 or Standard changes. Not notarized, installed or
published. Keep original documents backed up. Do not use two editions on
the same live library.

## Package

- File: `.build/Ryzomatic-0.10.0-Research-Pro-arm64-offline-b28-r48.dmg`
- Size: 8,181,310,002 bytes. SHA-256:
  `fcd5fe723ee4b500083402f1a7ec1dbb07fe97957aa44ec520541e80a0edaf14`
- Signed arm64 executable SHA-256:
  `746d41ff01aa9260725b46200dd3b400f6c0e9dafe6d22181b1f2f49a4562287`
- The five source and evaluation hashes recorded in the
  [freeze report](ACCEPTANCE-BUILD28-REVISION48.md) matched.
  Both the input app and the mounted image passed strict ad-hoc signature,
  bundle, executable, resource seal, offline manifest and Writer asset checks.
  Image verification, the pinned scientific model checkpoint and mounted
  offline WebKit tests passed.
- The current checkout's historical span933-pro.json differed from the
  signed app. Packaging therefore takes the three historical span files
  from the signed verifier resources. All 18 historical evaluation data
  files match the original release's SHA256SUMS. These are not M7 results.
- Allow space for the installed app (about 8.8 GiB), a first-use local
  model cache (about 6.1 GiB) and working space in addition to the DMG.
  Apple Intelligence requires a supported Mac with the macOS model ready.
  It is not embedded in the image. Llama and Qwen are bundled.

## Checks performed

| Scope | Result |
| --- | --- |
| Writer and native host | Offline 300-page, 43,504-word save/reopen with tracked input, custom menus, comments, templates, citations, complex Office Math, figures and cross-references passed. One- and eight-page PDF text checks passed. |
| Compatibility fixtures | Microsoft Macintosh Word template metadata and styles survived Writer editing. Split Zotero fields, refresh, missing-item refusal, tracked edits, signed quantities and formatting protections passed. macOS textutil independently read the corrected prose, cached citation and bibliography. This is not a Word round trip. |
| References | Four CSL styles, Zotero fixtures, BibTeX, RIS, CSL JSON and vault checks passed. |
| Packaged local models | Mounted DMG, isolated server: Llama 3.2 1B and Qwen 3 8B both corrected the protected-citation proofreading example exactly. Separate BYO GGUF test passed private and loopback generation, duplicate and invalid import rejection, removal and inventory preservation. |
| Library and integrity | 1,000/1,000 restored, interrupted writes and tampering detected, cache repair preserved imported models. Detected 500/500 changed quotes and 500/500 changed numbers; 0/500 control alerts. |
| Search and reading | Four PDF fixtures, 61 pages and 2,495 searches in 90 seconds. OCR provenance, graph, highlights, collections and bookmarks passed. |
| Narration | Piper, Kokoro, six language examples, streaming, selection, pause, highlighting, page transitions, M4B decode and cancellation passed. |
| Visualization | The standalone app lacked the adjacent sample file. The complete mounted DMG passed: 266 native files checked, seven Python tests, preview, OCR, cancellation, and three playable 720p movies with changing frames and networking denied. |
| Startup and exit | Six isolated signed-app launches and external quits, including two with 10,000 books. Both metadata files saved each time, exit 0, no forced fallback. Window 0.309 to 0.634 s; shutdown 0.067 to 0.225 s. Not a clean-machine installation test. |
| M7 experimental | Apple-assisted and network-denied verifier controls each retained 8/8 exact sourced answers and 8/8 required abstentions. Archived order audit: 136 pairs, no new refusal asymmetry or lost reverse records. No new scientific benchmark run. Revision 48 verified 0/20 comparisons on the last fresh sample; the scientific publication gate remains failed. |

## Outstanding compatibility checks

Microsoft Word and Zotero desktop were not installed. The Word script
exited 77 (skipped). On a test Mac with Word, run
`bash Writer/word-roundtrip.sh`. For a manual round trip the combined
fixture is `.build/Ryzomatic-0.10.0-b28-r48-Word-test.docx`.
Save a copy in Word, inspect the editable equation, styles and revisions,
then from Writer run `WRITER_WORD_SAVED=/absolute/path/to/resaved.docx node acceptance.mjs`.
The fixture contains a fictitious item. For actual plug-in refresh use
the separate [live Zotero procedure](ACCEPTANCE-0.10.0.md) with a test
library, not that fictitious reference. Validate the install and offline
first launch on a clean Mac with adequate space before distribution.

## Reproduction

From desktop/macos with the frozen app and local test dependencies, use
the original build 28 sample PDF directory. The packaging script refuses
to overwrite the output. Provide a scratch directory with at least 10 GiB
free in addition to space for the final image. APFS cloning is required.

```sh
bash Writer/test.sh
bash Writer/compare.sh checks
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash Writer/compare.sh papers byo
ruby Writer/order-audit.rb revision47 revision48
bash Writer/package-r48.sh "$SAMPLE_DIR" "$SCRATCH_DIR"
core=(PageLayout.swift PaperLayout.swift BM25.swift Verification.swift StudyScope.swift
      Citations.swift Workspace.swift Models.swift Knowledge.swift Integrity.swift
      Academic.swift Ranking.swift Maintenance.swift GraphTools.swift Extraction.swift
      Discussion.swift Lab.swift Project.swift Intelligence.swift Review.swift Local.swift
      Audiobook.swift Narration.swift Research.swift Visualization.swift PaperTools.swift
      DesktopAI.swift WriterSupport.swift)
swiftc -j 5 -target arm64-apple-macosx14.0 "${core[@]}" VisualizeView.swift VisualizationCheck.swift -o .build/r48-visual
node Writer/test-image.mjs Research-Pro --r48 --visual
app="$PWD/.build/Apple-first/Revision-48/Ryzomatic Research Pro.app"
swift LaunchCheck.swift "$app" 4 --pairs --external
swift LaunchCheck.swift "$app" 2 --external --library --large
work=$(mktemp -d "$PWD/.build/r48smoke.XXXXXX")
swiftc -j 5 -target arm64-apple-macosx14.0 "${core[@]}" Acceptance.swift Smoke.swift -o "$work/suite"
ln -s "$app/Contents/Resources/Offline" "$work/Offline"
for mode in acceptance endurance references narration; do
    sandbox-exec -p '(version 1)(allow default)(deny network*)' /usr/bin/env -i \
        PATH=/usr/bin:/bin HOME="$work" CFFIXED_USER_HOME="$work" TMPDIR="$work" "$work/suite" "--$mode" || exit 1
done
```
