# Ryzomatic for macOS 0.10.0 Apple-first (build 31)

Local-first companion to the web reader, built with SwiftUI, PDFKit and
AVSpeechSynthesizer. Building requires macOS 14+, Apple Command Line Tools,
Node.js and npm. The first build installs locked dependencies under Writer.
The packaged editor needs no npm, web server, cloud API key or network.

From the repository root:

    bash desktop/macos/build.sh
    open desktop/macos/.build/Ryzomatic.app

The app is ad-hoc signed for the build machine, not notarized for distribution.
Quit the app before replacing an installed copy.

## Desktop AI

Use **Settings and maintenance > Device > AI provider** or the Ask picker.
The choice covers passage chat, library answers, Research Lab, project
assistants, Writer, and review drafting. A new profile uses the macOS system
voice; existing voice choices, Kokoro and Piper remain available.

- **Automatic (Apple first)** uses the on-device Foundation Models framework
  on macOS 26+ when available. The offline editions select their own bundled
  engine if the system model is unavailable. Refresh after enabling Apple
  Intelligence. A failed generation is never retried on another provider.
- **Apple Intelligence** explicitly requires Apple's on-device model.
  Its initial download and language availability are managed by macOS.
  Build with the macOS 26.4 or newer SDK to include token budgeting.
- **Bundled models + GGUF** runs the offline server on demand. Select a model
  in Ask or use Command-Shift-M to import a trusted single-file GGUF. Standard
  includes Llama 3.2 1B; Pro adds Qwen 3 8B. Both are retained.
- **My models (local Ollama)** uses an independently managed local server.
  Set its loopback port in Device (default 11434), then select a model in Ask.
  Cloud-tagged models are filtered. Use a trusted server; Ryzomatic cannot
  control how a third-party process handles its inputs.

The small development app has neither bundled models nor the offline research
assets. In the full editions, indexing, ranking, OCR and strict verification
are independent of the generator. Without an available Apple or BYO model,
strict answers can still use the verifier without a proposed span. Replaying
a recorded model requires a versioned local model; Apple provides no digest.
See [the initial controls](ACCEPTANCE-APPLE.md) and
[real-paper results and build 28 DMG checks](ACCEPTANCE-BUILD28.md).

## Writer

Open **Writer** (Option-Command-W) or **Projects > Write**. Use **File**
for templates, DOCX import, snapshots and export. The expanded Insert ribbon
includes captions and cross-references. **References** imports the local
Zotero library. Reimport older references to link verified item URIs.
Items marked **Zotero** insert structured Zotero ADDIN fields; other items
insert ordinary Word references. Use **Insert Zotero bibliography** for the
linked citations and **Refresh Zotero fields** with the local API enabled.
External and complex plugin-managed records should be refreshed in Word.
Passage revisions appear as tracked edits. The equation control accepts
linear math and supported LaTeX, including aligned equations and matrices.
Use **Strict audit** to review claims against indexed sources.

For proofreading, Llama 3.2 1B passed the RC2 regression in both editions.
Qwen 3 8B preserved the formatting but missed the subject-verb correction.
Microsoft Word and the desktop Zotero plugin still require live testing.

This is an isolated test build. Back up the library and quit other editions
before testing. Keep originals of imported files; the project limit is 24 MiB
per DOCX. See [Writer acceptance and packaging](ACCEPTANCE-0.10.0.md).

## Theme

`Theme.swift` holds the accent color and the appearance choice. It sets both
on the whole app, because menus and sheets ignore modifiers on the reader's
views. Add `.themed()` to the root of each new sheet or popover. The accent is
repeated in `Accent.xcassets` (run `compile-accent.sh` after a change; needs
Xcode) and `Writer/writer.css`. `check-theme.sh` opens real menus in each
theme. macOS cannot tint a native menu's background, so in Sepia menus are
light with the green highlight.

`bash Writer/install-pro.sh` builds, tests, packages and installs Research Pro
on a Mac that has the pinned revision 48 image in `.build/`.

## Strict Academic Mode 3.0 preview

Enable Strict Academic Mode in Settings and choose **3.0 Preview** in
Verification. The 2.6 default and the 2.7, 2.8 and 2.9 options remain available.
The preview checks answer clauses, consults a second reader for disputed
spans, and uses grouped development data for confidence calibration.
The inspector exposes supporting passages and evidence requiring review.
Opening an older index can take longer while PDF text offsets are checked.
Verification is experimental. Read the [0.9.3.3 acceptance
report](ACCEPTANCE-0.9.3.3.md) before using it for research.

## PDF Studio

**Test candidates, not a stable release.** Both offline arm64 editions
include PDF Studio. See [earlier PDF Studio tests](ACCEPTANCE-0.9.3.0.md).
Back up your library and quit the other edition before testing.

Import `Example.pdf` and `Revision.pdf` from the disk image. With the first
PDF selected, use the document magnifier, Command-Option-Shift-P, or
**PDF Studio** in the command palette. Command-Option-P still controls speech.

- **Page evidence:** click the second 14 on page 1 to check the West row
  against the original. Switch to Markdown, export CSV, or on page 2 save
  the figure crop as PNG or animate it with Manim.
- **Chapters:** open, search, ask about or narrate a page range detected
  from the PDF outline or chapter headings. Ask uses the selected local model.
- **Compare versions:** select the revision to inspect the changed number
  and negation on page 2. Comparison is by file page, not semantic alignment.
- **Prepare papers:** choose PDFs and an output directory for structured
  text, source coordinates, figures, a text-only EPUB, searchable restored
  scans, chapter PDFs or document metadata removal.
- **PDF organizer:** choose page order, rotate, append or attempt recovery
  of a damaged file. Choose a new destination. Check copies before relying
  on them; rewrites can lose signatures, forms, annotations and outlines.

The plain development build omits the Python runtimes, model weights and
pypdf. Use the offline editions for PDF rewriting, EPUB and bundled Manim.
Check extracted tables, captions, OCR and AI answers against the originals.
Removing document metadata does not redact the content.

## Visualize a book

Both **Standard** and **Research Pro** offline DMGs include Manim
0.19.0, a private Python 3.12 runtime and the native libraries for all
three animation modes. No setup, network connection, separate Python, TeX
or FFmpeg installation is needed. Try `Visualization Examples.txt` on the
disk image. Quit the other edition first; both share your library.
See the [earlier 0.9.2.8 visualization tests](TESTING-VISUALIZATION.md).

Select a formula and choose the function icon in
the reader, **Visualize** in the command palette, or Command-Option-V.
Without a selection, the source is the current page (including offline OCR
when available). The formula menu lists detected expressions and examples.
On text-only pages the Terms view shows frequent words after filtering
common English words. No library index, model server or network is used.

Curve, Tangent and Signed area share a movable point, adjustable x range,
playback and an editable formula. The sampler accepts single-variable
expressions like `y = 2x² - 1`, `f(x) = sin(x)`, `g(t) = cos(2t)`, and
simple LaTeX such as `\frac{x^2}{2}`. Trigonometry uses radians. Check
PDF/OCR transcription before relying on a plot. This is not a symbolic solver:
slopes and signed integrals are numerical approximations on 480 intervals.
Very narrow features and discontinuities may be missed. Area starts at the
left bound and is unavailable after a detected gap. Adjust the range for
functions defined on only part of the real line.

**Render with Manim** creates a silent 1280 x 720 animation and opens an
in-app player with Save MP4. Rendering uses a fixed scene, never executable
text or TeX supplied by a book. Only the formula, plot range and mode are
needed by the render worker. Terms is a native chart, not a movie mode.

**Development builds only:** `build.sh` includes the scripts but not the
portable runtime. For local rendering, install the Command Line Tools and Homebrew
packages `uv cairo pango pkg-config`, then run `bash desktop/macos/setup-manim.sh`
once with internet access. It installs Manim 0.19.0 in a dedicated Python
3.12 environment under `~/Library/Application Support/Ryzomatic Tools/Manim`.
After setup, rendering works offline. Without it, the development app can
use the Command Line Tools Python for native previews.

From `desktop/macos`, run `python3 -IB test_visualize.py` for sampler tests.
For integration, compile the core sources in [TESTING-927.md](TESTING-927.md)
with `Visualization.swift VisualizeView.swift VisualizationCheck.swift`.
Place a link named `Offline` next to the test binary pointing to the app's
`Contents/Resources/Offline`. Run the binary with `--ui --movie` to capture
the sheet and check cancellation and movie playback using AVFoundation.

## 0.9.2.8 development: M1 and M2

These offline preview builds include **Strict Academic Mode 2.7 Preview** under
Settings > Strict Academic Mode > Verification. The default verifier remains
2.6. This preview is not in the 0.9.2.7 disk images. See the
[paired results and local checks](TESTING-928.md) before testing it.

## 0.9.2.7 release candidate

**Testing only.** Read the [acceptance report](ACCEPTANCE-0.9.2.7.md)
and [reproduction instructions](TESTING-927.md) before use. Back up your
library, which the two editions share. Never open both editions at once.

Strict Academic Mode 2.6 separates premise checks from answer selection.
It preserves independently extracted literal text when the generator disagrees
and requires a second document with a different fingerprint for Verified or
Corrected answers. Distinct files do not establish independent authorship.
Calibration is experimental. More answerable questions were answered correctly,
but more unanswerable questions also received a response. Check the source.

PDFs rebuild their cached layout once to capture column boundaries.
Re-index changed sources and rerun older queries for the new citation metadata.
The first launch of the large Pro bundle can still take longer than 20 seconds.

## 0.9.2.6 release candidate

**Testing only.** See the [acceptance report](ACCEPTANCE-0.9.2.6.md) and
[reproduction steps](TESTING-926.md). The two editions share a library. Back
it up first and quit one edition before launching the other.

Strict Academic Mode 2.5 ranks up to five reader spans and a literal generator
proposal per passage. It checks dates, scope, relationships and scientific
qualifiers before accepting evidence. A correction requires two different
documents with different fingerprints. Matching text does not establish
independent research. Verify all answers and confidence estimates against
the paper, especially for scanned pages, scientific statistics and tables.
Reindex older papers to capture new OCR and caption metadata.

## 0.9.2.5 release candidate

**Testing only.** See [the release report](ACCEPTANCE-0.9.2.5.md) and
[reproduction steps](TESTING-925.md). Both editions use the same local library.
Make a backup before testing; quit one edition before opening the other.

Strict Academic Mode 2.4 examines up to ten passages. A correction is a
literal statement of a reversed relationship found in two books. Verify
that the books are independent: different files can repeat a common source.
Other unsupported premises are withheld, not rewritten. The historical
calibration chart uses old labeled QA responses, not labels for your library.
The distribution next to it covers the currently selected findings.

Newly indexed evidence stores a source fingerprint, available PDF geometry
and an optional exact answer span. The reader selects the whole passage when
the answer repeats inside it. Ambiguous stale excerpts without valid offsets
are rejected. A changed source still requires reindexing and a new query.

## 0.9.2.4 release candidate

**Testing only.** See the [acceptance report](ACCEPTANCE-0.9.2.4.md).
Strict Academic Mode 2.3 screens question premises and compares literal spans
from distinct passages. Abstention means the available text did not establish
an answer. A match does not establish scientific validity. Inspect the page
and original wording, especially for tables, OCR and multi-column papers.
Reindex older documents to capture page labels, layout and source fingerprints.

The reader journals interrupted saves and records unfinished audiobook exports.
The [reliability report](reliability924.html) is generated by `python3 charts924.py`.
Run `python3 release924.py` with local evaluation logs to check promotion criteria.

## 0.9.2.3 release candidate

**Not cleared for production.** See the [paired scorecard](ACCEPTANCE-0.9.2.3.md).
Strict Academic Mode 2.2 in Settings or Ask distinguishes Verified, Supported,
Ambiguous, Contradicted and Insufficient. Verified indicates corroboration by
model signals, not proof of truth. Supported excerpts require interpretation.
The other three states withhold an answer. Open Extended evidence for the
source text or the chart for model estimates. Estimates trained on short
English QA and scientific claims may transfer poorly to a real library.
Manuscript checks can split claims and flag opposing evidence and statistical
or causal inconsistencies. Inspect source pages before using the results.

Closing the last window quits the app. The reader cancels work and attempts
to save the library and workspace before shutting down local workers. Avoid
force-quitting during writes. The local gate is `python3 release923.py`; it
requires evaluation artifacts and does not control the remote repository.

## 0.9.2.2 release candidate

**Not cleared for production.** See [the scorecard](ACCEPTANCE-0.9.2.2.md).
Strict Academic Mode 2.1 checks generator and reader spans separately. It can
withhold an answer for a possible premise conflict, an unresolved disagreement
or insufficient confidence. Inspect the chart in Ask and verify the original
page. Scores estimate span accuracy, not truth. These checks are English-only
heuristics and can reject correct text. Pro uses a larger DeBERTa reader.

When the bundled provider is selected, its server starts on demand.
An interrupted first cache copy is retried on the next start. Run the local
release gate with `python3 release922.py` after collecting the test artifacts;
the gate reports failures separately from creation of test disk images.

## 0.9.2.1 release candidate

See [the scorecard](ACCEPTANCE-0.9.2.1.md) for the failed refusal and Pro
accuracy gates. Both offline editions include page BM25, weighted reciprocal
rank fusion, adaptive passage windows, MiniLM reranking, an English RoBERTa
span reader and a DeBERTa inference model. Strict Academic Mode 2.0 is opt-in.
Use the chart button in Ask to inspect new checks, including saved Lab results.
Old answers lack scores. A generator disagreement or abstention is not a veto:
the independent reader may still return an exact quote. A high contradiction
score vetoes the span. Neutral evidence does not. Check the page yourself.
Projects > Check citations reports a separate NLI assessment alongside the
existing warnings. Full verification requires the offline package, even when
using an external local generator.

## 0.9.2 release candidate

Read [the evaluation](ACCEPTANCE-0.9.2.md) before relying on generated text.
Retrieval and refusal targets were missed. Strict Academic Mode is an opt-in
control in Settings > Device and Ask. The answer must be copied from a supplied
passage, otherwise the app abstains. An exact span can still answer the wrong
question. The mode blocks free-form writing and discussion generation, uses
extractive reviews and does not retroactively verify old outputs.

Ask and the research agent combine native lexical and semantic ranking with
query variants, neighboring page chunks and a bundled ONNX cross-encoder. The
external-server path uses native ranking without the bundled cross-encoder.
The agent's Evidence menu exports its run and replays recorded inputs against
the same installed model digest and mode. The JSON includes sensitive source
passages, hashes and parameters, not full PDFs. Replaying can produce new text.
Changing the source library requires a new run. Old runs without traces can
still be read but cannot reconstruct original inputs.

Projects > Screen includes PICO/SPIDER, separate A/B decisions, risk-of-bias
and certainty prompts, with final adjudication and exported worksheets. These
are local reviewer slots, not authenticated or blinded accounts. Compare
methods in Gaps and check individual sentences in Verify. Causal language,
significance, source concentration, metadata, quotation, terminology and
overlap checks are English heuristics, not proof or plagiarism determinations.
History distinguishes manual snapshots from accepted AI-assisted edits, not
keystroke-level authorship. Edited AI suggestions are still AI-assisted.

## Release 0.9.1

See [the acceptance scorecard](ACCEPTANCE-0.9.1.md) for measured results and limits.
Use Command-comma for setup, layout, reading preferences and maintenance.
The library sidebar's Workspace menu and Command-K navigate research tools.
The headphones menu previews the voice or resumes the last spoken sentence.
Export queues run serially while the app stays open; cancel clears the queue.

Both editions initially use the existing library. Quit previous versions before
opening either edition. A per-library lock prevents concurrent 0.9.1 writers.
The Pro edition has separate preferences. Export a library to an external drive
for an independent copy. The backup is a plain directory of document copies,
library and workspace JSON and checksums. It includes private notes, saved
projects, citations and listening positions, not app preferences, imported
models, or derived indexes. Restore trusted snapshots only: checksums detect
corruption, not malicious replacement. Restore creates a verified separate
library selected on next launch; the original is retained. The automatic
snapshot runs once per launch day for nonempty libraries and retains three
versions. Manual backups are not pruned. Storage reports logical document
bytes; APFS clones can share physical blocks without merging library records.

For Pro replace both occurrences of Ryzomatic Standard in the mounted-image
test command with Ryzomatic Research Pro. The additional --acceptance mode
uses disposable fixtures without requiring model assets.

## Offline ARM64 edition

On Apple Silicon, run `bash desktop/macos/offline-dmg.sh` from the repository root.
The build host needs Homebrew Ollama, uv, jq, the standard llama3.2:1b model
(ollama pull llama3.2:1b) and the environment from setup-piper.sh. The script
fetches Ollama, Kokoro ONNX and the voice bank, verifies the runtime and
model digests, and creates `.build/Ryzomatic-0.9.3.3-Standard-arm64-offline-rc.dmg`.
The Manim build also needs `pkg-config` and a managed CPython 3.12. See
[the build instructions](TESTING-VISUALIZATION.md) for runtime caching.
For Research Pro, also run `ollama pull qwen3:8b`, then build with
`bash desktop/macos/offline-dmg.sh Research-Pro`. The Pro image includes both
models and their license files. Standard and Research Pro have distinct application names and
share a workspace, but have separate server caches. Back up the library
before switching versions; older versions may discard new project data.
Move any existing image aside first. See Offline.txt for notices. This is for
local use, not a notarized public release.

The bundled provider starts its own loopback server with cloud disabled. It
copies the bundled model to ~/Library/Application Support/Ryzomatic/Server
on first use to keep metadata writes outside the app. Allow about 4 GiB
for Standard or 15 GiB for Pro, excluding the DMG. Piper uses the included
Python interpreter and Lessac voice. The separate setup steps below are for
the standard edition.

To exercise a mounted image from this directory, use a fresh test directory:

    testdir=$(mktemp -d)
    ln -s "/Volumes/Ryzomatic Standard/Ryzomatic Standard.app/Contents/Resources/Offline" "$testdir/Offline"
    bash build-paper-checks.sh
    cp .build/930/suite "$testdir/smoke"
    env PATH=/usr/bin:/bin "$testdir/smoke" --offline

This runs muted multi-page Kokoro playback, checks selection boundaries,
highlights and pause/resume, renders Piper speech, initializes the app's
server data and asks the bundled Llama model a passage question. It also checks
six-language speech, AAC decoding, page range limits, export cancellation,
collection boundaries, annotation storage and cross-document citation links.
Use --references instead of --offline to check the packaged citation processor,
format conversions, a synthetic Zotero response and temporary vault exports.
Use --models to exercise graph construction, context and memory reporting,
inference, load/unload and GGUF import/removal in a temporary model library.
This test reuses the bundled model weights under a second name. It does not
modify the user's Ollama store or require a download.

## References (offline edition)

Open References with Command-Shift-B or Command-K. From document suggests
fields from PDF title and author attributes, the filename, and the first year
and DOI found on page one (including cached OCR). Review these suggestions,
especially dates and author names. No online DOI lookup is performed.

Use Plus for manual entry or import a UTF-8 BibTeX, RIS or CSL JSON file.
Use "Family, Given; Family, Given" for multiple authors. Link records to
documents using Edit or link. Duplicate imports are skipped by Zotero key,
DOI or matching title with compatible year and author fields. Existing edits
are kept. Removing a document unlinks its reference rather than deleting it.
References are saved locally in workspace.json.

Copy the current citation, citation key or reference in APA, MLA, Chicago
author-date or IEEE. Export uses every visible row, so filter by collection
or search first. Numbering for a single preview starts at 1. The bundled
processor produces plain text; review output for style and metadata accuracy.
Exchange covers common fields only, not attachments or all item-specific fields.

### Zotero

Start Zotero and enable communication with other applications in Settings
→ Advanced. Choose Import → Import local Zotero library. Ryzomatic reads
top-level items in the personal library at 127.0.0.1:23119 on demand. This
is an import, not automatic synchronization. Show in Zotero opens a linked
record. For the reverse direction, export RIS and import the file in Zotero.
No cloud credentials or direct database access are needed.

### Obsidian

Select a reference and Export to Obsidian. Choose the vault root. Ryzomatic
writes Ryzomatic/Reference-<stable UUID>.md with the citation, key, optional
Zotero link and linked document's notes, highlights, tags and listening
bookmarks. Add personal text under My notes, outside the generated markers.
Re-export replaces the marked block only. Missing or ambiguous markers stop
an update. Markdown is written locally; any vault sync is managed separately.
Use Show in Finder or Open in Obsidian. Neither third-party app is bundled.

## Reading and speech

Use Command-O for unlocked PDFs, UTF-8 text or Markdown (displayed as text).
Select text to read just that passage. Otherwise playback starts on the current
page. The infinity toggle continues onto subsequent pages. The reader follows
the active sentence with a PDF highlight or a caption for OCR text. The
speaker beside an answer reads the answer independently.

The offline DMG includes 41 Kokoro voices: English (28 US and UK), Spanish (3),
French (1), Italian (2), Brazilian Portuguese (3) and Hindi (4). Auto language
selects a voice for each sentence using Apple's local language recognizer and
defaults to US English for unknown or unsupported languages. Short or mixed
sentences can be misidentified. Select a specific voice to override detection.
This does not translate documents. Piper Lessac and system voices remain
available. Set the voice and rate before starting. Neural
playback keeps one model process alive per session, streaming one sentence
at a time with one sentence of lookahead. Long sentences are split into
shorter spans. Audio stays in memory.

For the standard build only, install uv and run `bash desktop/macos/setup-piper.sh`
from the repository root. This downloads Python, Piper and the US English
Lessac medium voice once. Restart the app and select Piper in the voice menu.
The runtime and weights live under ~/Library/Application Support/Ryzomatic/Piper,
outside the standard app bundle. The offline DMG needs no setup.

## Accessible reading

Command-Shift-R switches between PDF and reflowed text, including indexed
OCR. Adjust text size (16-44 pt), line spacing, high contrast and sentence
following in the reading view. Playback marks the sentence with a bar, a
highlight and a selected accessibility trait. Display settings persist locally.

- Command-Option-P: play, pause or resume.
- Command-period: stop.
- Command-Option-Left/Right: previous or next page.
- Command-D: save a listening bookmark.

## Audiobook export

Command-Shift-E opens M4B export. Choose the whole book, a page range
(inclusive, starting at 1) or a selection made in the PDF view. Choose
Kokoro or Piper and the desired speed. macOS system voices are playback-only.
Export uses the same OCR, cleanup and pronunciation rules as narration.
The result is a single AAC audio track without chapter markers. A temporary
file in the destination directory is finalized before replacing the target.
Cancel with the X in the progress row. No audio is sent to a server.

## Listening

The Listening tab contains narration settings and the current document's
bookmarks. Stop playback to change settings. Cleanup affects speech only,
not the stored PDF, search index, selection or text supplied to chat.

- Layout cleanup defaults on. It joins words hyphenated across lines and
  skips likely page numbers and repeated first/last lines on adjacent pages.
  Disable it for documents where these heuristics remove useful text.
- Citation skipping is optional. It recognizes bracketed numeric citations
  and common parenthesized author-year citations, not every citation style.
- Stop at references is optional. Continuous narration stops at a standalone
  References, Bibliography or Works Cited heading. Explicit selections remain
  readable even in those sections.
- Pronunciations are stored locally for all documents and chat read-aloud.
  Enter a case-sensitive word or phrase and its spoken spelling, choose Add
  or Update, then Save. Longer matches win; replacements are not recursive.
- Command-D saves the currently playing or paused sentence. When idle it
  saves the start of the current page. Play a bookmark from the Listening
  tab or use its menu to rename or delete it. Positions use the source page
  and UTF-16 offset, not elapsed time. Replacing OCR text can shift a position.
  Removing a document also removes its bookmarks.

## Research workspace

Command-K opens commands, collections and documents. Opening a document adds
a tab. Close a tab without removing the document. Use Compare to open a
second read-only PDF view, or Command-Option-F to hide the side panels.
Choose System, Light, Dark or Sepia from the appearance menu.

Use the folder button to create a collection and select members. Right-click
a collection to edit, nest or delete it. Parents include their descendants.
Membership can overlap. Deleting a collection preserves its documents and
promotes its children. Importing into a collection adds the document to it;
identical files reuse the existing copy. Document menus also manage favorites
and the reading queue.

Command-Shift-H saves a colored selection, comment and optional tags. Without
a selection the editor uses the current page. Multi-page selections create
separate entries for each range. Marks filters by document, color or text,
including tags, and exports visible results to Markdown. Highlights are
applied to the in-memory PDF, never to the original. OCR marks show text
rather than approximating coordinates on a scan.

## Research Lab (0.9.0)

Open Command-Shift-J or use the command palette. Both packages include
All-MiniLM 22M for local evidence reranking. The builder caches pinned model
files in .build/minilm, checks digests, and ships the license. The private
Ollama server installs the extra blobs before publishing the model manifest
on upgrade. Apple and BYO use the offline cross-encoder for reranking.

- Agent: create a plan from a question. Compound questions can split into
  separate retrieval steps. The plan checks alternative explanations and
  limitations before synthesizing collected evidence. Approve one step or
  run all. Pause cancels the unfinished step; resume retries it. Completed
  steps persist locally. Archive a plan by starting a new one. Reports are
  Markdown drafts. The native index screens the library; MiniLM reranks up
  to eight candidates, not every full text. Links verify where text came
  from, not that every inference follows.
- Deep reading: choose a page and passage. Compare another document's
  opening passages, ask for explanations or a quiz, then submit a follow-up.
  Paragraph boundaries depend on extracted text. Equation explanations use
  available text only, not an equation parser or a proof checker.
- Audio: edit alternating speaker turns, draft a discussion from a run or
  narrate its Q&A. Playback highlights the active turn. The local Kokoro
  voices support configurable pauses and a slower second speaker. Dictionary
  matching can ignore case. Export as AAC in an M4A container.
- Memory: save interests, evidence, notes and hypothesis revisions. Daily
  and weekly views are rolling on-demand digests, not scheduled notifications.
  Rediscovery uses current indexed papers, excluding already linked sources.
- Processing: select documents and a destination. The batch creates a fresh
  directory and per-document folders. Preserve original native text separately;
  inspect candidate column ordering, delimited table rows, figure crops above
  English captions, reference boundaries and footnotes. Scans use Vision and
  report mean recognition confidence. PDF extraction cannot reconstruct
  missing math characters or guarantee correct reading order. Partial output
  remains after cancellation.
- Graph: the link menu adds named relationships and exports JSON or GraphML.
  Publication years connect topics via linked reference metadata. Review
  evidence adds methods and possible conflicts. Semantic neighbors are
  bounded to 160 concepts. English cue words are not independent verification.
- Recovery: library.json and workspace.json keep one previous valid snapshot
  beside each file, including recently deleted entries until the next write.
  Missing or undecodable metadata can recover from this copy; a damaged file
  is retained for inspection. These backups do not include source PDFs.
  Integrity checks cover file presence and project/collection membership.
  Searches cache up to 16 queries until indexing or removal changes the library.
  Critical thermal pressure stops batch work and agent steps at boundaries.

## Projects (offline editions)

Open Command-Shift-P. The folder menu creates and switches between projects.
Project state lives in workspace.json. The PDF library is shared. Removing a
book clears its screening record and linked project insights, not quotations
already copied into manuscript text or snapshots.

- Screen: add library records or collections, set eligibility criteria, review
  duplicate candidates (same normalized title or DOI), assign stages and record
  reasons. Mark studies Included to use them for analysis. Quality checklists
  are prompts, not validated scales. Export the flow and evidence as Markdown.
  Counts reflect current decisions, not a full PRISMA compliance assessment.
- Gaps: enter a question and compare at least two included, indexed documents.
  The app checks rare words and opposing direction cues in selected findings,
  then asks a local model to compare methods and propose hypotheses. Inspect
  source excerpts: signals apply only to this sample, not the entire field.
- Write: select a PDF, drag a citation or selected quotation, or append it with
  the buttons. Choose included studies or a saved review for the outline.
  AI edits require acceptance. Long drafts are processed in parts, so review
  transitions and citation accuracy. Preview and exports support a limited
  Markdown subset. DOCX and LaTeX use static references, not live fields.
- Verify: use one claim per line with [@key, p. 1]. Checks flag missing keys,
  low overlap, possible polarity reversals and numbers absent from the closest
  indexed chunk. These signals do not establish entailment. Export the report
  and open linked evidence to check it yourself.
- History: take snapshots, compare with the current draft and restore. Accepting
  an AI revision or restoring a snapshot preserves the previous draft.
- Models: choose local generation models per project. Automatic routing estimates
  free plus inactive memory, preferring a smaller model for query expansion and
  larger models for writing and reasoning. Semantic indexing itself stays native.
  Standard ships Llama 3.2 1B. Pro adds Qwen3 8B. Both can use imported models.

## Review Studio

Open Review Studio (Command-Shift-L), choose an indexed collection or individual
documents, and enter a research question. Synthesis compares main passages.
Literature review also compares designs and limitations. The evidence matrix
shows source text, page numbers, OCR provenance and screening status. Click a
citation to read the original. Reopen the studio to return to the saved draft.
Edit sections, add notes, duplicate to revise the scope, or export Markdown
with references and CSV evidence. Removing a book removes its associated reviews.

Screening ranks passages by topic similarity, shared words and English cues.
An identical normalized main excerpt counts once. At least two distinct matches
are required. Groups of up to five documents are compared separately. Labels
refer to the passages supplied to the local model, not verified entailment.
Basic vocabulary and numeric checks fall back to excerpts on failure. Check
all claims, especially disagreement, missing information and OCR, before use.
This is not a systematic search or a study quality assessment.

## Library research

Ask defaults to the whole library. Choose a document, collection or active
sidebar group to narrow retrieval. Wait for the selected sources to finish
indexing. Each research question searches independently. The app uses local
embeddings and keywords to select up to eight passages per subquestion for
Ollama, prioritizing different documents. This is retrieval, not an exhaustive
review of every page. The built-in model supports JSON responses; external
models must support the same Ollama chat format.

Expand a numbered link to read the saved quote, or click it to open its page.
The app checks source IDs and keyword overlap and looks up the original text
when opening a citation. It shows a warning when the excerpt no longer matches.
These checks cannot establish factual accuracy or logical support. Inspect
the quotations and original context. When citations fail validation, the app
can show candidate passages instead of a generated answer.

Search (Command-Shift-F) ranks passages across imported documents using
Apple's local English sentence embeddings and keywords. If the English model
is unavailable, only keyword matching is used. Select a result to open its
page. Results show the best passage per page, up to 100 pages. Notes and
chat are not indexed.

## Knowledge graph 2.0

Select Graph to explore documents, concepts, topic clusters, authors,
references and annotations. Click a node to recenter, drag nodes or the
background to rearrange the view, and pinch or use the magnifiers to zoom.
The canvas shows up to ten neighbors with different types represented.
The side list contains all matching connections. Search all nodes by name,
filter by type or choose a different document. Layout changes are temporary.

The graph uses reference metadata and annotation tags, plus up to twelve
weighted terms per document. Shared concepts with the same set of two or
more documents form a topic cluster. Similarity and cluster edges are
suggestions, not proof of a citation. A linked record describes the document
itself; a mention is a matching DOI or @citationKey in another document.
Mentions are limited to identifiers present in the local reference manager.
The viewfinder beside a relationship opens the indexed evidence when
available. Check OCR against the original scan. Authors with identical names
are grouped; spelling variants are not automatically reconciled.

On import or first launch, Vision recognizes pages without selectable text
offline. The viewfinder button runs OCR on a page with incomplete text or
displays a cached scan. Recognized text feeds search, page chat and speech,
without modifying the PDF. Check scans against the original for OCR errors.
Wait for indexing to finish for complete results. Unencrypted text and
vectors are cached in per-document .research.plist files beside the library.

## Model manager

Command-Shift-M or the CPU button opens the manager for the currently
connected server. The offline edition includes Llama 3.2 1B. To add a model,
select the built-in server, then Import GGUF and choose a trusted single-file
chat model compatible with Ollama. No automatic downloads, cloud models or
split files. Model files may require substantial additional disk space.
Use Apply and use to save a profile and activate the selected model.

Settings include context length, maximum output, temperature, top P and
how long to keep a model resident after a request. Profiles are stored
separately by server mode and model name on this Mac. They affect chat and
research, not speech or the search embeddings. Low temperatures work best
for structured citations. Models must support JSON chat for research.

Load and Unload control the private runtime. Remove is available only for
imports in Ryzomatic's own namespace and leaves the source file untouched.
External Ollama models can be selected and tuned but are managed externally.
The four-second memory monitor reports Ollama model allocations, not whole
system memory pressure. GPU memory on Apple Silicon shares physical RAM;
do not add the GPU figure to the total. Hardware guidance is approximate.

## Local chat

The offline DMG bundles Ollama and Llama. For the standard build only,
install Ollama and a local text model, e.g. run ollama pull llama3.2:1b (one-time
download). Start Ollama inside the app, or run ollama serve and refresh the
model list. An app-started server runs with cloud features disabled and is
stopped on quit. An existing server stays running; only use a trusted local
server. External mode connects to 127.0.0.1:11434, rejects redirects and filters out
cloud and remote entries. It does not download models automatically.

In Current passage mode only, each question uses the first 6,000 characters of the page or selection including
its label, plus up to four recent messages for that document. It is not a
whole-book search. Responses appear when generation completes.

The app stores document copies and unencrypted notes, position and chat history
in ~/Library/Application Support/Ryzomatic. Removing a book removes the local
copy and associated records, not the original. No sync with the web app.
Annotations live in library.json. Collections, favorites, queue and research
answers with quoted sources live in workspace.json, also unencrypted. Removing
a book removes research answers citing it. Back up the entire library before
upgrading; avoid running different app versions against it simultaneously.

## Smoke test

After building, from this directory:

    bash build-paper-checks.sh
    cp .build/930/suite .build/smoke
    .build/smoke
    .build/smoke llama3.2:1b

Only the last command requires a running model server. Tests use temporary
synthetic content and check installed voices without playing sound.
