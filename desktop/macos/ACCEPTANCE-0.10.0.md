# Ryzomatic Writer 0.10.0: Apple Silicon RC2 (build 27)

**Not cleared for production manuscripts.** The Writer branch is based on
`8426f3d`. It does not merge P1, change the scientific models or claim new
scientific benchmark scores. The 0.9.3.3 evaluations in the images describe
the base release. Do not run different editions against the same live library.

## Decision before integration

The isolated evaluation built two browser bundles with the same synthetic
DOCX input. The test opened one chapter or 300 chapters separated by page
breaks, clicked the body, typed a marker, saved and inspected the OOXML.
Both retained the typed edit, chapter count, a simple table, Office Math and
a synthetic Zotero field instruction. The fixture is not a real Zotero library.

| Unmodified engine | JS bytes | 1 chapter | 300 chapters |
| --- | ---: | ---: | ---: |
| WordInWeb 0.3.11 | 3,100,266 | 80 ms | 113 ms |
| Folio React 0.55.2 | 5,641,439 | 218 ms | 262 ms |

These are individual offline Chrome runs to a click and Home, not sustained
editing benchmarks. CSS is excluded. WordInWeb was selected for the smaller
bundle, native citation and equation operations and quicker readiness here.
Folio and Playwright are evaluation dependencies only.

The denser regression subsequently exposed dropped keystrokes in WordInWeb
during background repagination. Synchronous layout preserved the input but
took 14.6 s for 10 keystrokes. The production build adapts the pinned
engine's busy state: prevent pointer edits against stale coordinates, allow
keyboard input and use its existing dirty-layout pass. A version guard fails
the build if the patch no longer matches. The isolated comparison is unpatched.

## Acceptance evidence

| Milestone | Observed | Remaining release checks |
| --- | --- | --- |
| M1 Editor | 300 forced pages, 43,504 words; all text survived tracked typing, reflow and re-open (149 ms for 10 keys in one run). Narrow ribbon and comment gutter checked. | Sustained natural reflow, memory and accessibility. |
| M2 References | Split ADDIN ZOTERO_ITEM and ZOTERO_BIBL fields, stable preferences, URI identity, cached results, local refresh and unresolved-item refusal tested with fixtures. Word citation fields retained. | Real Zotero library and Word plugin refresh. Only Writer-created single-item links are eligible for Writer refresh. |
| M3 Reading | Split PDF and Writer views, single-page quote and page marker. Page-marked text autosaved in browser test. | Exercise actual PDFKit selections and source navigation in the full UI, including scans. |
| M4 Math | Strict LaTeX to Office Math: sums, nested fractions, radicals, aligned arrays, matrices and integrals survive re-open. Unknown commands rejected. | Not a full TeX compiler. Verify visual fidelity and editability in Word. |
| M5 Objects | Table round trip; inserted PNG, SEQ caption and REF cross-reference persisted in saved OOXML. | Check floating figures, long tables and page numbering in desktop Word. |
| M6 Assistant | Diff-based Word insertions and deletions retain bold and italic runs and linked fields. Ambiguous edits, added headings, paragraph breaks, changed numbers and citations rejected. | Manual review required; larger changes crossing formatting boundaries can be refused. |
| M7 Strict audit | Local verifier integration; native tests flag missing citations, unknown sources and unavailable pages. | Human adjudication and end-to-end evidence scoring on real manuscripts. A pass is not proof a paper is correct. |
| M8 Review | Comments survive re-open; accept/reject tracked typing, legacy project loading, formatting-only snapshot retention and workspace restoration pass. | Test process interruption, semantic revision comparison and real Word tracked-change round trips. |
| M9 Templates | Journal, thesis and dissertation starters created with title and section headings. | Not journal-specific or university-compliant formatting. |
| M10 Export | DOCX, native WebKit/PDFKit 1-page and 8-page PDF with text checks, Markdown and TeX smoke tests. | Text exports flatten rich elements. Validate visual fidelity and clean-machine installation. |

DOCX is the authoritative rich manuscript, limited to 24 MiB per document.
The audit and Markdown/TeX exports use a text projection. Keep original
documents and back up the library. Neither image is notarized.

## Interoperability

An empty [Microsoft Macintosh Word 14 template](https://github.com/python-openxml/python-docx/blob/master/src/docx/templates/default.docx)
with no initial paragraph was opened, edited and reopened in Writer. Style
definitions and app properties remained byte-identical. The combined synthetic
fixture passed native WebKit reload and PDF citation display checks. The
Word and Zotero applications were **not installed** on the test machine.
These are file-level results, not a pass for either desktop integration.
All 16 XML and relationship parts in the combined fixture passed xmllint.
The macOS text importer read the corrected prose, inline citation and
bibliography. Its plain text output omitted the formula; the structure was
verified separately from the saved Office Math XML.

To exercise the remaining checks:

1. On a Mac with Microsoft Word, run `bash Writer/word-roundtrip.sh` after
   building. The script requests automation access to save a unique synthetic
   document in Word and checks the result in Writer. Exit 77 means skipped.
   The fixture contains a fictitious Zotero reference; it is not a live library test.
2. In a disposable library, enable Zotero's local API. Import using References.
   Insert a Zotero-labeled item and Zotero bibliography, edit the source year
   in Zotero, refresh in Writer, then export DOCX. Verify Edit Citation and
   Refresh in Word's Zotero plugin, reopen in Writer and check the reference
   identity and bibliography. Do not submit if Word requests
   repair or the plugin fails to find the item.
3. Check the styled revision, nested formula and bibliography in Word's UI.
   Confirm reject/accept retains styles and does not change the citation.


## Verified RC2 packages

Both images passed disk verification, strict ad-hoc signature checks,
comparisons with the signed executable, Info.plist and all three Writer web
assets, and mounted offline WebKit save/reopen and PDF text checks.

Both packaged CSL adapters processed a synthetic Zotero article, skipped its
attachment and produced APA, MLA, Chicago author-date and IEEE references.
The image checks used disposable homes and an isolated loopback server with
cloud access disabled, not a live library or an interactive SwiftUI run.

| Offline proofreading regression | Structure and citation | Exact correction |
| --- | --- | --- |
| Standard, Llama 3.2 1B | Pass | Pass |
| Research Pro, Llama 3.2 1B | Pass | Pass |
| Research Pro, Qwen 3 8B | Pass | **Fail: unchanged verb** |

For the single RC1 regression sentence, both Llama tests produced exactly
"The experiments were repeated twice [@smith2020, p. 2]." No model introduced
the RC1 heading or extra paragraphs. Qwen returned "was" rather than "were".
The Research Pro image test exits nonzero on this assertion. Do not infer
general model accuracy from one item. Use Llama for this proofreading case
and manually review the result. Do not promote this candidate as a fully
validated release.

SHA-256:

    21e82f6ba4aa58816d6fe278fdf676d99856577838fe6131832f7db36df06fbc  Ryzomatic-0.10.0-Standard-arm64-offline-rc2.dmg
    4d6dae03d018addec50d3b5e84e3251d646bbac1c8a227debf587795dfe11492  Ryzomatic-0.10.0-Research-Pro-arm64-offline-rc2.dmg

## Reproduction

Run from `desktop/macos` on Apple Silicon with Xcode Command Line Tools,
Node/npm and Google Chrome in /Applications. Only dependency installation
needs a registry or populated npm cache. No cloud credentials are required.

```sh
npm ci --prefix Writer --ignore-scripts --no-audit --no-fund
cd Writer
npm run evaluate
node probe.mjs
cd ..
bash build.sh
bash Writer/test.sh
```

The native tests deny network access with sandbox-exec; the browser context
is offline and checks there are no HTTP requests. The workspace fixture
uses a disposable library. The tests do not launch the user's installed app.

The packaging script requires the SHA-256 pinned 0.10.0 RC1 images under
`.build/` and the test host built above. It stages the release in a
temporary disk-image shadow and does not overwrite RC1. For the optional
template test place the linked template at `Writer/evaluation/word-template.docx`
before running the suite.

```sh
bash Writer/package-offline.sh Research-Pro
bash Writer/package-offline.sh Standard
node Writer/test-image.mjs Research-Pro
node Writer/test-image.mjs Standard
```

Packaging checks the baseline identifier and version, compares offline
scripts, runs the pinned-model checkpoint, regenerates checksums, ad-hoc
signs, verifies the image and mounted app, compares its signed executable,
Info.plist and Writer web assets, then runs the WebKit and PDF checks from
the read-only volume. The separate image test uses a synthetic Zotero record,
the bundled CSL runtime and a disposable loopback-only Ollama instance.
