# Research Pro 0.10.0 build 30: Writer, menus and formula selection

Local Apple Silicon build, ad-hoc signed, not notarized. Source baseline:
`d74132dadeb6243ccb411fad6272bfe42dac083f` with the local Writer and
Apple-first changes overlaid in an isolated export. All 84 macOS files
differing between the Writer branch tip (8426f3d) and that commit matched
the committed versions byte for byte. No P1 experimental code was promoted.
M7 remains experimental. No new scientific benchmark claim.

## Writer

- `bash build.sh` and `bash Writer/test.sh` passed. Tested blank draft typing,
  caret and selection editing, repeated text targeting, stale-target refusal,
  bold/undo/redo, tracked edits, comments, autosave and restore. The large
  fixture contained 300 pages and 43,504 words.
- WebKit delivered the selected word from the custom menu. Reopening DOCX,
  linked field retention, equation structures, citation protection and PDF
  export checks passed. This was not a live Microsoft Word or Zotero session.
- `Writer/WriterAITest.swift` passed with the on-device Apple model: a
  synthetic sentence selected in WebKit was proofread, the citation stayed
  intact, and the tracked edit survived saving and reopening. This is a
  workflow test, not a measure of every provider or rewrite style.

## Menus and plotting

- PDF right-click and Control-click, selected text bounds, clicked page and
  action dispatch passed. A generated PDF stored both a raised and an ordinary
  2 as plain digits. Both page and line projection recovered the exponent;
  the baseline digit and the PDFKit quotation were unchanged.
- Plotting is for supported single-variable expressions. Review the selected
  formula before plotting. Complex layouts, rotated scans, implicit equations
  and arbitrary LaTeX are not guaranteed to be recognized.
- With networking denied, `test-visual-bundle.sh` passed all nine parser
  tests, page and selection checks, Vision OCR on a generated scan, the native
  preview, cancellation, slope and signed area checks. Manim rendered playable
  silent 720p tangent, curve and area movies with changing frames.

## Package and installation

- `.build/Ryzomatic-0.10.0-Research-Pro-arm64-apple-first-b30.dmg`, 1,770,817,234 bytes.
- SHA-256: `cb3fc82207f0866a7d241bb36b6ed07e8f877c80f089cd0ead3e21d1aa7aad18`.
- `bash Writer/package-local.sh` verified the original revision 48 DMG, retained
  the pinned verifier assets and offline runtimes, and checked that no Ollama
  model store, GGUF, model blobs or safetensors were bundled. The mounted
  plotter script matched the build source. Both build 29 and 30 DMG
  checksums passed. The original build 29 installer remains available.
- Strict signature verification passed on the installed arm64 build. Both
  isolated launches with networking denied saved their disposable workspaces
  and quit normally. The Apple proofreading test passed again with the
  installed editor. The 1,971-file metadata snapshot, including content hashes
  of library/workspace JSON and preferences, matched before and after.


