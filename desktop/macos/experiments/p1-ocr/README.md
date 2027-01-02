# P1 offline OCR experiment

Separate executables, not part of either desktop edition. No app dependency,
model integration, API, model training, generated TeX execution or packaging.
Results and gate decisions: [acceptance record](../../ACCEPTANCE-0.9.3.3.md).

## Reproduce

From `desktop/macos`, on Apple silicon with macOS 26 and its SDK, stage the
public data and weights **once** while online. Use a fresh experiment folder
and only the selected public one-page PDFs in the three input folders.
The scripts check hashes for model files and reference JSONL. The headers,
labels and resize parameters of the two ONNX exports are fixed in the adapter.

```sh
E=.build/930/p1-eval
D=.build/930/independent
S=experiments/p1-ocr
uv venv --python 3.12 "$E/venv"
PY="$E/venv/bin/python"
uv pip install --python "$PY" --only-binary=:all: rapid-latex-ocr==0.0.9 \
  numpy==1.26.4 onnxruntime==1.22.1 opencv-python==4.11.0.86 \
  tokenizers==0.21.4 pillow==11.3.0 matplotlib==3.10.3
curl -fsSL --retry 2 --create-dirs \
  'https://github.com/RapidAI/RapidLaTeXOCR/releases/download/v0.0.0/{decoder.onnx,encoder.onnx,image_resizer.onnx,tokenizer.json}' \
  -o "$E/formula/#1"
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/Xenova/table-transformer-detection/resolve/187ac355617c8fee3d69c00d461ecf8eb8a4a5b7/onnx/model.onnx' \
  -o "$E/detect/onnx/model.onnx"
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/Xenova/table-transformer-structure-recognition-v1.1-all/resolve/76c3afa174a0f36bafa9438934f57dcdb6e486a5/onnx/model.onnx' \
  -o "$E/structure/onnx/model.onnx"
BASE=https://huggingface.co/datasets/allenai/olmOCR-bench/resolve/54a96a6fb6a2bd3b297e59869491db4d3625b711/bench_data
curl -fsSL --retry 2 --create-dirs "$BASE/{table_tests,old_scans_math,arxiv_math}.jsonl" -o "$D/#1.jsonl"
"$PY" -B "$S/score.py" --list | while IFS= read -r pdf; do
  curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/$pdf" -o "$D/$pdf" || exit 1
done
```

Compile and export. This step uses Apple Vision, PDFKit and the unchanged
production extractor. The exporter has no annotation reader. Both table
paths see identical literal OCR text; mismatched re-reads stop export.
Native output is separate from model inputs.

```sh
swiftc -j 8 -target arm64-apple-macosx14.0 PageLayout.swift PaperLayout.swift \
  BM25.swift Verification.swift Citations.swift Workspace.swift Models.swift \
  Knowledge.swift Integrity.swift Academic.swift Ranking.swift Maintenance.swift \
  GraphTools.swift Extraction.swift Discussion.swift Lab.swift Project.swift \
  Intelligence.swift Review.swift Local.swift Audiobook.swift Narration.swift \
  Research.swift Visualization.swift PaperTools.swift "$S/Export.swift" -o "$E/export"
"$E/export"
```

Run each candidate in a separate network-denied process. The score step
is independent of inference. A re-export invalidates predictions if the
metadata or page pixels change. Missing files are errors, not abstentions.

```sh
OFFLINE='(version 1)(allow default)(deny network*)'
"$PY" -B "$S/test_evaluation.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" tables
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" math
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/controls.py"
"$PY" -B "$S/score.py" --check
```

`--check` writes `scores.json` with gained and lost reference IDs before
exiting nonzero for regressions or lack of improvement. Without that
flag, a completed diagnostic is not an acceptance pass. The script checks
minimum conditions, not automatic approval. Re-run the native regression
suite separately. Never use a union chosen by the reference answers.

## Scope

- [RapidLaTeXOCR](https://github.com/RapidAI/RapidLaTeXOCR): ONNX CPU,
  default temperature, seed 0 per page, 256-token cap, one draft per
  native equation region, excluding separately localized equation numbers.
  Only pixels enter the decoder. The 20 clean Matplotlib MathText fixtures
  are fixed synthetic inputs to test the decoder separately from detection.
- [Table Transformer](https://github.com/microsoft/table-transformer/blob/main/docs/INFERENCE.md):
  Xenova ONNX detection and v1.1-all structure recognition on CPU. RGB,
  longest side 800, bilinear resize, ImageNet normalization, 0.5 minimum
  class probability, 20-pixel padding around detected tables. This is a
  conservative local adapter, not Microsoft's full postprocessor. Exclude
  rotated detections, projected headers and spanning regions. Require one
  OCR token centered in a unique row and column, one token per cell.
  Keep gaps. Recheck text, UTF-16 offsets, source box and PDF digest.
  This checks provenance, not the semantic correctness of every placement.
- [olmOCR-Bench](https://huggingface.co/datasets/allenai/olmOCR-bench/tree/54a96a6fb6a2bd3b297e59869491db4d3625b711/bench_data):
  only verified labels. Rank PDFs per task by eligible label count descending
  then path ascending. Use all historical math pages, the first 12 arXiv
  math pages, and consecutive sets of 12 table pages (numeric targets
  with at least one directional neighbor). Keep the existing exact criteria.
  This is a local forced-OCR diagnostic, not the official benchmark protocol.
  Labels are sparse; a non-match is not necessarily a transcription error.
  Extra pages were new to this local test, not guaranteed unseen by the
  pretrained models. Do not tune thresholds on them.

## Follow-up: detection and fallback

Keep the previous environment and frozen inputs. Stage
[Pix2Text MFD](https://huggingface.co/breezedeus/pix2text-mfd/tree/fc3797af79391c32ed0d56f8b5f437b5a49271be)
and [PP-FormulaNet-plus-L](https://huggingface.co/ningpp/PP-FormulaNet_plus-L-ONNX/tree/c5ce7e9396d82baaee4a939900836ddf436ec109).
The MFD model card and embedded ONNX license metadata differ. Resolve
redistribution terms before any packaging. No weights are committed.

```sh
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/breezedeus/pix2text-mfd/resolve/fc3797af79391c32ed0d56f8b5f437b5a49271be/mfd-v20240618.onnx' \
  -o "$E/MFD/mfd-v20240618.onnx"
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/ningpp/PP-FormulaNet_plus-L-ONNX/resolve/c5ce7e9396d82baaee4a939900836ddf436ec109/{encoder.onnx,decoder_model_merged.onnx,tokenizer.json}' \
  -o "$E/PP/#1"
"$PY" -B "$S/score.py" --fallback --list | while IFS= read -r pdf; do
  test -f "$D/$pdf" || curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/$pdf" -o "$D/$pdf" || exit 1
done
```

Recompile the exporter as above before using `--only-new`. The next
12 ranked table pages (37-48) form the fresh split. The two PP runs
use the same decoder, control expressions, exact scoring and full math
denominators. Use separate network-denied processes after staging:

```sh
"$E/export" --only-new
"$PY" -B "$S/test_evaluation.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" tables
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/controls.py" --pp
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/formula_net.py" native
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/formula_net.py" detected
"$PY" -B "$S/score.py" --fallback --tables-only --check
"$PY" -B "$S/score.py" --fallback --decoder native --check
"$PY" -B "$S/score.py" --fallback --decoder detected --check
```

Only the table-only check passes. Both combined checks are expected to
exit nonzero on this revision. See `scores-fallback-tables.json`,
`scores-fallback-native.json` and `scores-fallback-detected.json` under
`$E`. The original experiment's commands remain available.

- `native` supplies the existing region coordinates, not the native
  transcript. `detected` uses only the page image. Letterbox to 768,
  threshold strictly above 0.5, suppress overlaps at IoU 0.45, pad by
  three source pixels. Only display detections go to the decoder.
- The local CPU adapter crops margins, fits the long edge to 768,
  centers on black, normalizes by 0.7931/0.1738 and uses the ONNX
  decoder's greedy token output with a per-crop cache. This is not the
  official Paddle pipeline. Blank or unfinished crops at the 256-token
  cap abstain; they do not shorten the benchmark denominator.
- The fallback consumes the frozen detector rectangles and proposed
  cells. Native grids always remain intact. Reject any proposal whose
  detector or cell extent overlaps a native grid, or that lacks two
  rows with two shared populated columns. Drop both competing proposals
  on overlap. Check every added cell against the original Vision tokens
  before scoring. No reference label participates in proposal selection.

## Segmentation and independent audit

Use the preceding environment and pinned revision. This adds ranked
arXiv pages 13-24 and table pages 49-60. The scorer checks for repeated
PDF bytes and for holdout path or source URL overlap. This cannot rule
out pretraining overlap or alternate URLs for the same paper.

```sh
"$PY" -B "$S/score.py" --fallback --holdout --list | while IFS= read -r pdf; do
  test -f "$D/$pdf" || curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/$pdf" -o "$D/$pdf" || exit 1
done
"$E/export" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" tables --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/formula_net.py" detected --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/segments.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reconstruct.py"
"$PY" -B "$S/test_evaluation.py"
"$PY" -B "$S/score.py" --fallback --holdout --decoder segmented --check
"$PY" -B "$S/audit.py" --render --check
```

Run the last two gates independently. Both intentionally return nonzero
for this checkpoint. Omit `--render` if Poppler is unavailable. The
original table-only comparison excludes the new holdout.

- Keep every display result. Supplement with up to five non-overlapping
  inline detections per page in descending confidence order (minimum 0.60,
  width at least 4.5% of page and twice the height). Only retry a display
  that hit the token cap. Split it at blank horizontal bands and require
  two or three independently completed relation lines. Never combine
  mutually exclusive hypotheses to increase match counts.
- The reconstruction step writes inert, review-only JSON in `$E/drafts`
  containing PDF and input digests, source boxes, raw predictions, stop
  reasons and the final LaTeX. It does not read labels. Do not pass model
  strings to a TeX engine. The scorer checks the frozen display prefix,
  replays cleanup and verifies no previous display or raw segmentation
  hit was lost. Exact scoring itself has not changed.
- `review.json` is a source-image audit of all **emitted** fallback
  cells, not all cells in the PDFs. The reviewer was the coding assistant,
  using separate Poppler renders, not a second human or a second OCR
  opinion. No review values go to extraction, inference or label scoring.
  Each row has one code per column: `.` absent, `E` verified content and
  placement, `D` typographic difference, `X` wrong text, `P` wrong column,
  `F` fragment of a logical cell, `U` unresolved assignment. A location
  error takes precedence over an accompanying spelling error. Only
  `E` passes. The notes use one-based grid coordinates.
- The audit validates a fingerprint over the original PDF digest and
  the full proposed grid including text, UTF-16 offsets and boxes. If
  these change, review the new proposal against the source again. See
  `$E/cell-audit.json` for per-cell outcomes and `$E/source-tables/` for
  printed regions keyed by fingerprint. Exact label hits alone do not
  authorize indexing or publication.

## Multiline equations and cell verification

Continue with the same frozen inputs, models and pinned dataset. Stage
arXiv pages 25-36 and table pages 61-72, then all remaining eligible
tables (73-87, reported separately). Install Tesseract with English data
locally before disabling network access (tested with 5.5.3). No changes
to either desktop bundle are required. Preserve the previous predictions.

```sh
"$PY" -B "$S/score.py" --extended --list | while IFS= read -r pdf; do
  test -f "$D/$pdf" || curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/$pdf" -o "$D/$pdf" || exit 1
done
"$E/export" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" tables --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/formula_net.py" detected --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/segments.py" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reconstruct.py" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/extend.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/scientific.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/verify_cells.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
"$PY" -B "$S/score.py" --extended --check
"$PY" -B "$S/audit.py" --extended --check
```

Run the last two checks separately. **Both currently exit nonzero.**
Inspect `$E/scores-extended.json` for lost IDs and
`$E/cell-audit-extended.json` for the source review and pixel decisions.
Use `--render` on the audit to regenerate independent Poppler crops.

- The second pass retries only capped regions without completed child
  lines. Look for 2-12 distinct horizontal bands with at least 12 ink
  rows each. On a failed line decode or incomplete relation, retry the
  whole crop once (512 tokens). Emit one aligned draft only if every
  row has a top-level relation. Never score the prefix or individual
  lines as alternative guesses. Add up to four separate wide inline
  detections per page, ranked by width times confidence (minimum 0.55,
  width at least 8% of page and three times height). No overlap with
  previous crops. See `$E/extended` for raw attempts and `$E/scientific`
  for review-only strings. Structural checks are not a TeX parser or
  sanitizer. Never execute the drafts.
- Only supplementary tables enter `$E/checked`. Require the original
  Vision token, UTF-16 range and box, independent ruling-line support
  for each internal boundary, no entirely missing row or column and at
  least 80% of the token box in the proposed cell. Read the full inset
  crop separately with Tesseract (English, PSM 6, no text hints). One
  exact word at confidence 80 or higher is necessary, not sufficient.
  The preview keeps simple numeric values only with unique corroborated
  alphabetic row and column labels. Preserve blank positions, including
  withheld cells. Neither the audit nor benchmark labels select cells.
- The score gate compares exact expression IDs to the prior drafts,
  and preview target and neighbor IDs to the complete review proposal.
  The audit gate requires zero unverified admissions and no lost verified
  cells. A pass in the original unfiltered table trial is insufficient.
  These scripts do not write to the app's index.

## Specialist fallback and contextual verification

Start from the preceding checkpoint. Stage the pinned
[Pix2Text MFR 1.5 export](https://huggingface.co/breezedeus/pix2text-mfr-1.5/tree/1cef9f0bdcd6a4c63df7de1311fb0894593340cc)
and additional public PDFs. The adapter verifies the ONNX and tokenizer
hashes in `predict.py`. The network is only needed for staging.

```sh
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/breezedeus/pix2text-mfr-1.5/resolve/1cef9f0bdcd6a4c63df7de1311fb0894593340cc/{preprocessor_config.json,generation_config.json,tokenizer.json,encoder_model.onnx,decoder_model.onnx}' \
  -o "$E/MFR/#1"
"$PY" -B "$S/checkpoint.py" --list | while IFS= read -r pdf; do
  test -f "$D/$pdf" || curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/$pdf" -o "$D/$pdf" || exit 1
done
"$E/export" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" tables --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/formula_net.py" detected --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/segments.py" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reconstruct.py" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/extend.py" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/scientific.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/controls.py" --mfr
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/specialist.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/verify_cells.py" --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/context_cells.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
"$PY" -B "$S/checkpoint.py" --check --render
```

The last command currently exits nonzero. Inspect `$E/checkpoint.json`
for prior/new comparisons, source boxes, accepted label positions,
newly eligible data positions and blockers. Omit `--render` to skip
Poppler renders under `$E/source-math`. Network-denied inference never
receives dataset labels or audit decisions. Neither edition reads these
experimental artifacts.

- Add arXiv pages 37-48. Independently rank verified table pages with
  neighbor labels by count and path, excluding every previously selected
  numeric page and previously seen source URL. Take the first 12. Keep
  their mixed-format targets separate from the 215 numeric references.
- MFR runs on CPU (384-square bicubic RGB, normalization to [-1,1],
  greedy full-prefix decoding, start 1, end 2, 192-token cap). No text
  on incomplete, blank or unknown output. Retry abstentions only, never
  parents with accepted children. Add at most eight disjoint inline
  boxes ranked by confidence times width (confidence at least 0.55,
  width at least 2.5% of the page and 1.35 times height). Preserve all
  completed scientific drafts byte for byte. Only new drafts receive
  the single-cell array and atomic-script cleanup in `math_review.py`.
  Score one hypothesis per crop. All strings remain untrusted.
- The context pass reruns every original cell check against the source
  pixels. Refuse changes. Only try empty axis positions in supported
  layouts. Require two to four vertically stacked alphabetic words, one
  per line, each at least 80% inside its cell and tied to its own literal
  UTF-16 span. The second engine must return the whole ordered sequence,
  each confidence at least 80. Keep each word's evidence, never the text
  between noncontiguous spans. No imputed values or relaxed thresholds.
- The separate source review adds one-based axis coordinates to
  `review.json` and four grids to `context-review.json` (`R` = wrong
  row). Reject a changed grid, missing review, flagged admission or
  loss of any prior preview position. Compare target and neighbor IDs
  against native, complete proposals and prior preview independently.
  Correct cells withheld or no neighbor gain still block promotion.

Run the unrelated 933 suite using the desktop dependencies, not the
older OCR model runtime. With the local Research Pro install:

```sh
APP_SITE=".build/927/installed/Ryzomatic Research Pro.app/Contents/Resources/Offline/Piper/runtime/lib/python3.12/site-packages"
PYTHONPATH="$APP_SITE" "$PY" -B -m unittest discover -p 'test*933.py'
```

## Display structure and cell rereads

Reuse the frozen artifacts above, including `$E/context`, the same
PP and MFR weights, Poppler (`pdftoppm`) and English Tesseract. No
new model downloads. Run from `desktop/macos`:

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/display_structure.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/ruled_headers.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/independent_cells.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/structure_gate.py" --check
```

The last command **currently returns nonzero**. It reruns the preceding
checkpoint, inherits its blockers, verifies all original exact hits and
requires additional exact modern math. It also re-renders the original
PDFs to check stored geometry. See `$E/structure-checkpoint.json`:

- `math` has previous (key `native`) and new counts, lost and gained IDs.
  `displays` gives one string per previously unresolved display. Treat all
  strings as inert untrusted drafts. The files in `$E/structure-math`
  include the crops' source boxes, method, raw outputs and stop reasons.
  Only retry empty displays without existing children. Require complete
  rows on both sides of a recognized connector, square determinant grids
  and balanced fences on joined continuations. Never count parts as
  separate equations or choose a reading from the answer labels.
- `tables.headers` records parent/child paths. The structure model must
  first reproduce the frozen grid. A spanning region must overlap a
  detected heading and cover adjacent columns with a second heading tier.
  Check both the predicted and measured parent and child areas against
  literal Vision tokens and separate full-region OCR. Require a closed
  junction with at least 92% coverage on each rule and no divider inside
  the parent. Ignore only short strokes inside a corroborated word that
  crosses the projected divider. Keep ambiguous spans out of the index.
  `header-review.json` records the independent visual judgments.
- Filter `tables.cells` by `group == "withheld"` for the 130 positions.
  Row and column numbers are one-based; tokens retain their literal
  UTF-16 ranges and boxes. Each entry includes the separate crop reading,
  measured boundaries and full-cell reading when available. `closed`
  requires matching grid dimensions, four supported borders, a unique
  token at least 80% inside, and one exact whole-cell word at confidence
  80 or higher. `literal_only` is not positional evidence. `unresolved`
  is an abstention, not a relabeling. Keep the original evidence and
  row/column-label requirements even for `closed` cells. The rereader
  never reads reference answers or visual judgments; the gate joins
  them after inference. It rejects stale proposals, duplicated or missing
  positions, changed measured bounds and conflicts with prior judgments.

## Open layout checkpoint

Run the preceding structure checkpoint first. Its nonzero promotion
status is expected; keep its report, input PDFs, model predictions and
readings. From `desktop/macos` with the same variables:

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/row_context.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/structure_gate.py" --open-layout --check
```

The last command **currently exits 1**. See `$E/open-checkpoint.json`.
The original gate and `$E/structure-checkpoint.json` are separate. The
new gate compares the entire earlier cell/header audit and each previous
display, retains the earlier blockers and requires an exact modern gain.

- `displays`: only an unresolved two-line continuation can use
  `paired-fences`. Require two complete first-line decodes that differ
  only by a final square fence after unwrapping a single alignment row.
  Check tall stems and both arms on each line against PDFKit and a 2x
  Poppler render. Use a complete second line; reject conflicting complete
  alternatives. Reuse the whole-expression syntax and balance checks.
- `$E/row-context`: rerun the frozen structure model and reproduce the
  exact original proposal. Measure ink tracks on both renders, requiring
  correspondence to the same model rows and columns. The gate replays
  stored predictions and OCR, recomputes geometry and source checks, and
  rejects stale evidence. Only the gate reads the visual judgments.
- `row_context.evidence[].labels` retains the original tokens and UTF-16
  ranges plus the measured crops and label ranges. Require a projected
  parent, repeated indentation and populated child rows. Dot leaders
  need matching physical runs in both renders. No carry-forward through
  unreadable parents, duplicate siblings or ambiguous spans.
- `positions`: require a single complete heading row, at least three
  complete body rows with recurring alignment and persistent gutters.
  Skip sparse rows. Require one exact source token at least 80% inside the
  cell and covering at least 80% of the measured ink box on **each** render.
  The independent full-cell reading must match at confidence >=80.
  `borderless` records a second pass after removing horizontal rules from
  disposable copies. Any changed decision stops replay. These positions
  are not verified axis pairs. Do not export or index them.

## Modern notation and natural tables

Keep the preceding open checkpoint, including `$E/open-checkpoint.json`.
Recompile the standalone exporter with the command under Reproduce. With
the same pinned dataset revision, stage **only** the five one-page PDFs
named in [natural-review.json](natural-review.json) in a separate directory:

```sh
mkdir -p "$D/natural"
pages=()
while IFS= read -r name; do
  pages+=("$name")
  curl -fsSL --retry 2 "$BASE/pdfs/tables/$name" -o "$D/natural/$name" || exit 1
done < <("$PY" -B -c 'import json,sys
for row in json.load(open(sys.argv[1])): print(row["pdf"])' "$S/natural-review.json")
"$E/export" --natural "${pages[@]}"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/structure_gate.py" --modern --check
```

The final command **currently exits 1**. See `$E/modern-checkpoint.json`
and `$E/natural-retest.json`. The exporter takes filenames only. The gate
checks source hashes and original URLs for overlap with all preceding
cohorts. Physical bounds, column cuts and row centers are visual labels
in top-left pixel coordinates at 1,300 pixels on the longer side. Null
means a blank cell. The attendee names in the first column are checked
using SHA-256 of the literal UTF-8 string. No PDF text layer is used as
input to the recognizer.

- `changes` retains each prior draft and the one serialization scored
  in its place. No union of alternatives, score normalization changes,
  splitting of expressions or execution of TeX. The same representation
  rules are tested on every math split. See `math.*.gained` and `lost`.
- `natural.automatic` uses the page detector alone. `supplied` uses
  only the manually measured outer rectangle, never the reference rows
  or column cuts. For two-column layouts require an explicit header,
  at least four complete body rows, no rules or projected sections and
  two physical strips on every line. Existing open trials still require
  three columns. The scorer requires a literal, a one-based row and
  column, and a source token center in the right annotated region.
  Repeated tokens cannot earn duplicate credit. Abstentions count
  against coverage.
- `refined` is a development retry after seeing those results. Require
  one full-page detection, no previously placed tokens, a unique
  aligned block with a heavier heading on both renders, and a second
  structure prediction covering the same number of physical rows.
  For nearly duplicate row boxes (at least 80% intersection over union)
  require identical nonempty token-center assignments and withhold the
  entire disputed row. The inferred box never uses the supplied rectangle.
  A new document-disjoint test is needed before promoting this retry.

Build the native test executable with `bash build-paper-checks.sh --samples`.
Use the same NIST inputs as the scientific scan checks:

```sh
.build/930/paper --science --dev --verified-groups
.build/930/paper --science --verified-groups
```

The flag enables a separate review value for an unindexed numeric panel.
Two crop rereads at 3,000 and 3,900 pixels must both match the spaced
literal at confidence >=0.90, and comma grouping must be corroborated
on both axes. The raw UTF-16 span is still verified against its source.
Without the flag, `--science --dev` keeps the original literal-only
comparison. This mode is a diagnostic, not a change to production OCR.

## Archived offsets and fresh holdouts

Use the pinned weights and reference files above. Recompile the exporter
after updating the checkout. The two new splits are the remaining 57
verified arXiv pages in the pinned benchmark order (28, then 29), one
reference each. Do not select by decoder output. Acquire the PDFs once:

```sh
"$PY" -B "$S/holdout_gate.py" --list | while IFS= read -r name; do
  curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/arxiv_math/$name" -o "$D/math-blind/$name" || exit 1
done
"$E/export" --math-blind --only-new
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/blind_math.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/holdout_gate.py" --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/natural.py" --wrapped --check
```

- Inference uses exported images without reading labels. Score the same
  drafts twice: before and after the frozen `modern.py` serializer. The
  scorer checks the serializer hash, article IDs, URLs, content hashes,
  export identity and prior prediction fingerprints. A lost ID on either
  split or no new exact ID across both blocks the trial. The page-level
  drafts and changes are in `$E/holdout-checkpoint.json`. After this test
  the two splits are spent; do not tune rules on them.
- Reuse the five natural pages above **as development data**. The wrapped
  trial starts with a single page-level detection, not the visual reference.
  Require a supported structure, complete body rows, aligned columns,
  clear gutters and agreement on ink bands between the independent renders.
  One retry changes the structure model's aspect ratio for trimmed pairs;
  never OCR the squeezed image. Use the original word boxes and validate
  every line independently. A missing word, overlapping range, uncertain
  line break or visibly split single token can prevent a placement.
  Multiline display text is not a source quote; use `token.parts` for
  each word's original UTF-16 range and box. No column or row label is
  inferred from the reference. `$E/wrapped-checkpoint.json` retains the
  separate controls, errors and blocker list. Require all 111 occupied
  positions and both recovered wraps. This check currently exits 1 even
  for a suspected reference error. No label has been changed.

Rebuild the native harness with `bash build-paper-checks.sh --samples`.
The original 100-paper corpus, its immutable `.build/930/p1-anchors.json`
and a pre-existing research archive for the affected PDF are prerequisites:

```sh
P=.build/930/paper
A=.build/927/PaperLibrary/00000000-0000-0000-0000-000000000037.research.plist
F=.build/927/papers/1807.06212.pdf
"$P" --corpus --verify-anchors --source-archive "$A"
"$P" --order-check "$F" --verify-anchors --source-archive "$A"
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --no-stream-retry
"$P" --science --dev --verified-groups --review-markers
"$P" --science --verified-groups --review-markers
```

Only the opt-in archive run omits AppKit startup. This is a diagnostic
isolation, not a repair to the interactive PDFKit viewer. A digest match
is mandatory. Long single-line passages with matching physical selections
identify stale streams. At most eight document reopens try distinct
native access paths. Never splice offsets, modify the PDF, select by a
gold key or record a new baseline. On failure keep the live page.
Use `--trace-streams` for the position deltas.

Order checks report three different measurements. Physical identity
requires the same literals and boxes. An archive coordinate requires
the **entire** saved passage to match at the candidate occurrence, one
unambiguous saved address and at least 90% coverage of the selection by
its source boxes. Only live PDFKit starts and ends count as raw. With
`--source-archive`, every order must pass both address checks. The
no-retry control can exit nonzero even with perfect saved coordinates.

The marker experiment runs a separate image-only check on all 16 NIST
pages at 2,200 and 3,000 pixels. Both unmasked OCR passes must locate
the same unique, physically aligned tag. No tag is copied into the page
transcript. Report base numbers and the augmented count separately.
Require all printed tags and no incorrect added proposal in review mode.
Omit `--review-markers` to test the original page recognizer alone.

## Viewer sessions and native corroboration

Recompile the exporter and paper harness as above. The viewer experiment
uses the same selection helper as the opt-in Reader build. To compile
that app variant, add `-D P1_VERIFIED_VIEWER` and
`experiments/p1-ocr/ViewerCitation.swift` to the Swift compiler inputs in
the normal app build command and use a separate executable destination.
Neither edition enables the flag by default. From the same shell as above:

```sh
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --no-stream-retry
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --reuse-document
"$P" --science --dev --verified-groups --stable-markers
"$P" --science --verified-groups --stable-markers
"$P" --science-ui
"${E}/export" --natural --native-words "${pages[@]}"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/native_cells.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/check_glyphs.py"
"${PY}" -B -m unittest discover -s "$S" -p 'test_*.py'
```

The two viewer commands **still fail the historical raw-offset check**
when any live PDFKit offset differs. They use AppKit and real PDFView
selections. Reuse keeps one document for the three traversals (the
direct traversal then jumps within that document). Check current text,
physical bounds and saved identity after navigation. Do not report a
verified selection as a matching raw offset. The earlier archive-only
test remains headless. No baseline should be regenerated.

The marker trial runs unmasked Vision at 3,000, 2,200 and 2,600 pixels.
Two readings must agree on a unique physical tag. A conflicting third
observation vetoes the proposal. Check both supplementation of the page
detector and a second score excluding **all** base detections. Require
complete coverage and zero false proposals on the standalone check.
This tests locations, not formula contents.

The native table trial needs the wrapped checkpoint, the original five
PDFs and their exported rasters, plus the macOS word list for reviewing
line-end hyphens. It never replaces the OCR-only result. Use PDFKit
words in confirmed visual bands only for previously unfilled positions.
Keep their native boxes and ranges in `token.parts`, with per-line optical
readings in `audit`. Require another Vision reading when confident
optical readings conflict. Reject incomplete duplicate rows. Mark joined
words, ratio spacing and paired closing quotes as display interpretations,
not new raw literals. No output is eligible for indexing.

The score in `$E/native-checkpoint.json` includes both the untouched
references and a separately reviewed development score. See
[the four source corrections](natural-adjudication.json). The final
glyph audit uses Ghostscript (`gs`) and Poppler (`pdfinfo`) against the
pinned original PDFs, independently of OCR and proposal files. It checks
printed characters, not positioning spaces; inspect the printed page for
spacing. It is not a second human annotation. Do not use this adjusted
score as an independent holdout or as evidence of scanned-page accuracy.

## Isolated raw reads and optical table evidence

Run from `desktop/macos` with the variables above. Keep the frozen
anchors, archive, wrapped and modern checkpoints and existing grid
predictions. Use the macOS Vision runtime, Tesseract English, Poppler
and the local word list. The sample build compiles two independent
helpers into `$E`. To compare an optimized host, repeat the harness
compile from the build script with `-O` and a separate output path,
leaving the helper build settings unchanged.

```sh
bash build-paper-checks.sh --samples
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/raw_controls.py" "$F" "$A"
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --raw-reader --no-stream-retry
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --raw-reader --no-stream-retry --reuse-document
"$P" --corpus --verify-anchors --source-archive "$A" --raw-reader
```

The paired commands **must still fail** for missing in-process keys.
Read `METRIC isolated` separately. Do not refresh the baseline. The
worker gets only a PDF path, digest, page order, literals and rectangles.
It returns the page string and unique offsets with at least 90% mutual
area overlap. The parent checks the archived single-line pins on the
same native string, committing all or none of a page. It may retry
eight disputed pages with a fixed first-page warm-up, then traverse the
document forward and backward. No stored offsets are returned in place
of live ones. The corpus trial routes only the archive-matching PDF
through this experiment. Keep the AppKit and isolated results separate.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/stage_rasters.py" --all-tables
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/raster_review.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/neighbor_bands.py" --all-tables
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/neighbor_gate.py" --check
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/structure_gate.py" --modern --check
```

Staging checks PDF hashes and pins the 2x render to the original page
fingerprint. The wrapped-cell retry reads only image evidence, previous
shape and page OCR. It preserves existing positions. Uncorrected Vision
and Tesseract read crops of remaining lines. Ratio spacing and punctuation
require additional optical evidence; incomplete repeated rows stay out.
Display joins are not raw text addresses. Check the frozen and adjusted
scores separately in `$E/raster-checkpoint.json`.

The neighbor pass takes OCR tokens from predicted grids before scoring.
It requires consistent component boxes on both rasters, corroborated
local text and one reciprocal neighbor with a clear corridor. Unconfirmed
intervening proposals can veto a link. The scorer replays geometry,
source spans and support, deduplicates overlapping proposals and checks
against the frozen filtered and unfiltered comparators. Inspect all
matches per ID in `$E/neighbor-checkpoint.json`, including earlier cell
warnings and alternate positions. A matching pair is evidence for
local adjacency only. The final strict structure check is still expected
to fail; its whole-grid requirements are unchanged.

## Ordinary viewer, full cells and fresh scans

Use the sample build and variables above. For the optimized control,
repeat the build script's paper compile with `-O` and another output
path. Run both binaries as separate processes. Do not enable
`--raw-reader` in the following viewer tests.

```sh
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --prepare-viewer
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --prepare-viewer --reuse-document
"$P" --order-check "$F" --verify-anchors --source-archive "$A" --viewer --no-stream-retry
```

The last command is the unprepared control; expect raw misses. Inspect
raw, saved, live changes and moved counters separately. The new path
prepares a document before starting AppKit and hands the actual native
document to PDFView. Subsequent opens use the same immutable file bytes,
not the same PDFDocument unless reuse is explicit. A serial reader tries
at most six native initialization orders, then up to six more with
attributed text primed on the main thread. No page splicing. Every
candidate must independently match all applicable archived pins. The
test also checks live selections, geometry and the unchanged historical
key set. This is a blocking experiment, not the shipping reader.

Run `placement_gate.py` after the neighbor trial. It pins the complete
witness set, not just its count. [Reviewed regions](placement-review.json)
are subgrids in the original exported raster coordinates, in pixels
from the top left; rows and columns are identified by labels, not by
the earlier model's indices. Inspect the original table with both axes
before revising any region. The two locations for a repeated pair are
not interchangeable. Never use this review file as an inference input.

For the two new [scientific scans](physical-scans.json), repeat the
exporter compile under Reproduce, changing the output to
`"$E/export-scans"`. Ghostscript renders one page per source to an
image-only PDF in a separate working tree. The exporter runs forced
Vision OCR. Automatic proposals see neither the reference values nor
the row/column cuts. Supplied bounds and decimal spacing are diagnostic
only. Scoring uses the center of a token and rejects excessive column
overrun. Run the two strict checks separately; both currently fail.

```sh
NIST=https://nvlpubs.nist.gov/nistpubs/jres
curl -fsSL "$NIST/7/jresv7n6p1133_A2b.pdf" -o "$E/jresv7n6p1133_A2b.pdf"
curl -fsSL "$NIST/23/jresv23n2p197_a1b.pdf" -o "$E/jresv23n2p197_a1b.pdf"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/placement_gate.py" --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/physical_scans.py" --check
```

See `$E/placement-checkpoint.json` and `$E/physical-checkpoint.json`.
For the independent book transcripts, use the first sorted reference ID
per book at the pinned revision. These are not new titles. The harness
verifies a combined digest of the 20 files before processing any scan.

```sh
B=https://raw.githubusercontent.com/PedroBarcha/old-books-dataset/9a0378e1188741ac6061d51adac5a9eef1c59d20
IDS='{a006,b013,c015,d011,e009,f012,g006,h011,i012,j006}'
curl -fsSL --create-dirs "$B/300dpi/tiff/$IDS.tiff" -o "$E/unseen-books/#1.tiff"
curl -fsSL --create-dirs "$B/groundtruth/$IDS.txt" -o "$E/unseen-books/#1.txt"
"$P" --fresh-scans
"$P" --scans
"$P" --scans --shadows
```

Require every restored PDF to reopen with selectable text, unchanged
source bytes and aggregate normalized word error below 10%. Do not
infer numerical accuracy from this book-text score.

## Scientific grids and reference context

Keep the two earlier physical page exports, `physical-checkpoint.json`,
the neighbor artifacts and the four hash-pinned NIST PDFs. The following
commands use the same paths, tools and offline sandbox as above. The
first two source PDFs and the image-only exporter are required even if
the new trials are the only ones being rerun.

```sh
curl -fsSL "$NIST/12/jresv12n4p441_A2b.pdf" -o "$E/jresv12n4p441_A2b.pdf"
curl -fsSL "$NIST/048/3/V48.N03.A08.pdf" -o "$E/V48.N03.A08.pdf"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/numeric_gate.py" --stage-validation
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/decimal_ocr.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/numeric_gate.py" --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reference_gate.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Run the checks separately. The numeric check **exits 1** on the
low-resolution fourth page. Staging and scoring read the manifests.
Recognition does not: it takes only whole PNGs under
`$E/physical/.build/930/p1-eval/input/natural`. See `$E/numeric` for
the blind proposals, Vision readings, dot positions and Tesseract
digit groups. A crop showing a comma or bullet cannot be turned into a
number by substitution. A new crop must actually read a period with
unchanged digits, the ink must support it and the digit groups must pass
the normal independent confidence threshold. Negative numbers, exponents,
uncertain marks and unsupported glyphs are not automatically normalized.

The scorer replays geometry and numeric support, checks image hashes
and reports original-grid losses, cell crossings, collisions and changes
of grid or relative row/column offsets in `$E/numeric-checkpoint.json`.
A dash is an empty slot, not zero. A question mark indicates an
unscorable printed number and blocks promotion. The initial
[iron/steel challenge](numeric-holdout.json) became development data
after its failed first run. Do not cite the repaired score as a blind
result. [Aluminum](numeric-blind.json) is the separate first-pass check.
The new method covers regular numeric blocks, not full table semantics.

The [four contextual reviews](reference-context.json) run after the
unaltered optical and placement checks. `reference_gate.py` verifies
the exact pending set, rechecks the relevant ink, reads field components
and disambiguators and validates the manually reviewed financial context.
It does not fetch anything online. The period source is the cited SEC
exhibit, not the local page. `$E/reference-checkpoint.json` preserves all
possible locations and the need for context. A successful review means
the conditions were enforced, not that the four raw references became
four automatically indexable whole-cell pairs. The original placement
check must still fail without the context.

## Low-resolution decimals and scan restoration

Keep the four original image-only exports, source PDFs, physical
checkpoint and numeric predictions above. Use a separate directory
for the new scans. Only the downloads require network access.

```sh
curl -fsSL "$NIST/7/jresv7n6p1031_A2b.pdf" -o "$E/jresv7n6p1031_A2b.pdf"
curl -fsSL "$NIST/048/1/V48.N01.A01.pdf" -o "$E/V48.N01.A01.pdf"
curl -fsSL "$NIST/58/jresv58n2p89_A1b.pdf" -o "$E/jresv58n2p89_A1b.pdf"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/restore_gate.py" --stage
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/restore_gate.py" --run --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/restore_gate.py" --check
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Run checks separately. Both strict restoration checks **exit 1**
until all reviewed blocks pass. Staging uses only the main source
from each [frozen record](restore-holdout.json), never the clearer
transcription copy. The first four papers are development controls.
The three added papers must now be treated as seen for future tuning.
PDF hashes guard against identical files; check titles and alternate
editions manually before adding a new document.

`--run` saves the complete before/after evidence under
`$E/restoration`. Without it the gate regenerates the fade and
background correction in memory, checks raster identity and grid
geometry, and replays decisions from stored optical readings. It does
not rerun either OCR engine. See `checkpoint.json` for individual
slots, gains, losses, ambiguous positions, and grid offsets.

Only a page with no grid can be retried after illumination correction.
For an unsupported decimal, require a separate baseline component
at both contrast cuts before smoothing or thinning. The two restored
Vision views must agree and original high-confidence contradictions
veto the retry. Tesseract reads the digits on each side independently;
each side needs at least one high-confidence read and no conflicting
high-confidence read. These transformations are not independent
sources. No column statistics, inferred zeros or reference geometry
enter the recognizer. Simulated fades are paired diagnostics only,
not additional documents.

## Paired rows and pixelated digits

Keep the seven original and restoration controls, including the output
of `restore_gate.py --run`. New sources are separate works from those
controls. The [paired reference](paired-holdout.json) uses zero-based
pair starts and printed dashes, never inferred zeros. Treat these two
documents as seen for future development.

```sh
curl -fsSL "$NIST/39/jresv39n5p419_A1b.pdf" -o "$E/jresv39n5p419_A1b.pdf"
curl -fsSL "$NIST/12/jresv12n3p391_A2b.pdf" -o "$E/jresv12n3p391_A2b.pdf"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/paired_gate.py" --stage
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/paired_gate.py" --run --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/paired_gate.py" --check
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Run checks separately. Both strict checks **exit 1** with incomplete
coverage. `--run` uses the earlier frozen evidence on the seven controls,
reruns the baseline on the two new scans and their pixelated versions,
and runs the new candidate on all inputs. Without `--run` the check
reconstructs geometry and replays stored observations without OCR.
See `$E/paired/checkpoint.json` and the per-page evidence files.

The fallback can run only when the earlier restoration path has no
cells. It considers measured columns, groups local baselines, checks
for an outside brace spanning each pair and requires a repeated pitch.
Short dashed leaders provide positive evidence of empty positions.
The gate scores whole pairs against the original page coordinates,
not just matching values, and counts exact transcription separately.

The pixel retry never replaces a supported number. It checks the
original decimal mark and two whole readings before separately reading
the digit groups with inserted spacing. Cuts depend on ink width and
height, not the predicted word length. Contradictory confident digit
readings veto a retry. The simulated pixel test uses area downsampling
to 40%, global Otsu thresholding and nearest-neighbor enlargement. It
must not be pooled with real scans.

## Digit verification and paired transcription

Keep the previous nine scans and all their paired-gate artifacts. Run
from the macOS project directory. Use the existing Python 3.12 evaluator
and the system fonts listed in `synthetic_digits.py` and
`digit_controls.py`. Only the first command needs network access.
The dependency directory, weights and artifacts are local to the ignored
build tree, not runtime resources. Do not enable these readers in either
edition.

```sh
uv pip install --python "$PY" --target "$E/decoder-deps" --only-binary :all: torch==2.8.0
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/synthetic_digits.py" groups
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/synthetic_digits.py" lines
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/digit_gate.py" --run --check
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/digit_controls.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/digit_gate.py" --check
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Run checks separately. Both digit checks and the font control currently
**exit 1**. Training uses random strings in eight fonts with blur,
resampling and binary thresholds, not the evaluation documents. The
digit group reader and the whole-line reader have separate seeds,
training examples and architectures. Neither reads reference labels or
supplied cell positions. Model scores are not calibrated probabilities.
Replays require the same weight hashes and raster bytes. Retraining on
different hardware can change the weights; regenerate the evidence with
`--run` after any retraining. The reproduction run used MPS for training
and CPU for inference.

Only unsupported positions are eligible. The candidate follows local
rules, reassembles long broken tracks on bitonal pages, checks the
decimal in the source crop, and compares the complete line with both
digit groups. Conflicting original numbers or signs veto a retry. A
truncated prefix is exempt only if the original crop clipped the right
edge and the point is at the same physical location. A rule recognized
as a separate bar token must be outside the corrected crop. Tesseract
must confirm both groups. If it abstains without a conflicting vote,
both Vision views must instead confirm each group with all model scores
at least .95. Mark tails below both baselines are withheld.

See `$E/digit-probes/checkpoint.json`, per-scan evidence, and
`$E/digit-probes/V48.N01.A01-audit.md` for the 46 individual decisions.
The second invocation without `--run` recomputes geometry and decisions
from stored predictions; it does not rerun the models or optical engines.
The separate `type-controls.json` records the two unused fonts and
random seeds, including erased signs. A font with no correct positive
examples fails even if every non-target was withheld.

## Text figures and whole-cell evidence

Keep the digit weights, page records and type controls above, including
the failed checks. The following readers use random synthetic examples
in 15 training faces with additional resampling. The two model-selection
faces and all control fonts are excluded from training. The checkpoints
and review forms are experiments only. Run each command separately:

```sh
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/figure_styles.py" groups
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/figure_styles.py" lines
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/figure_gate.py" --run --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/figure_gate.py" --check
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/figure_controls.py" --run
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/figure_controls.py" --run --fresh
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Both page checks currently **exit 1** for incomplete transcriptions.
The two typography checks pass; omit `--run` to replay either one.
The original strings share two seeds across fonts. The fresh set uses
one different seed per font, with two additional typefaces. No page
labels enter training or recognition. The replay checks the previous
evidence digest, model weights, image bytes and crop coordinates, then
compares previously correct cells and pair placement individually.

Only withheld cells are eligible. A secondary point detector requires
one compact mark at three contrast levels and clear gaps on both sides.
For text figures the decimal can be higher than the lowest digit.
Reject ambiguous tails. Require a complete line and split-group match
from at least one model pair. Do not replace a competing original number
or sign. A clipped prefix needs the same point and a wider crop; a bare
fraction needs both original digit groups confirmed at that point.

Both intact Vision renders must read the entire literal. Require a
matching Tesseract line or, when absent, agreement of both model pairs,
all four Vision line views, a matching Tesseract group and no competing
isolated Vision number. A conflicting full numeric reading or Tesseract
digit vetoes the proposal. Isolated Vision can invert 6 and 9; it is
not treated as an independent whole word. Repeated views of one engine
are stability checks, not statistically independent votes.

See `$E/figure-probes/checkpoint.json` for per-page verified results and
separate proposal scores. For a blind reading use only the PNGs and
`$E/figure-probes/real-scan-V48.N01.A01.pdf-flat/transcribe.md`. The
neighboring `observations.json` contains model drafts and optical reads;
`$E/figure-probes/V48.N01.A01-audit.md` includes references. Do not
give these last two files to a reviewer before recording their answers.
The form has no route back into the verifier.

## Degraded print and reference audit

Run from the macOS project directory after the figure and type runs.
Keep the earlier model files and observations. The only new training
inputs are random numbers printed with the original eight training
faces. MPS training and CPU inference used the same isolated PyTorch
environment. Commands are separate: all four strict checks below
currently **exit 1**. Omit `--run` for replay.

```sh
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/coarse_digits.py"
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/coarse_gate.py" --run --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/coarse_gate.py" --check
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/coarse_controls.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/edition_audit.py" --run --check
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

The primary run has no dependency on the audit. It recomputes all
earlier positions, verifies hashes, compares retained cells and pairs
and writes `$E/coarse-check/checkpoint.json`. Counts under `drafts`
are proposals for eligible regions before verification, never a
second set of accepted values. Only previously supported prints from
the same grid can serve as shape examples; the target row and both
adjacent rows are excluded. No recovered value becomes a template.

A detached digit can lose orientation when OCR reads it separately.
To resolve this case require examples of all ten digits, matches in
three separate rows at cosine similarity >= .97 in each orientation,
a margin of .025 over competing digits and the correct original split
readings. The inverted shape must explain the actual detached token.
Both Vision and Tesseract must confirm the upright literal in two
intact views. Never reinterpret a fused competing number, sign or comma.
The separate coarse-reader route needs prior line and split agreement
and intact optical confirmation. Old and new typography tests retain
all errors, including ambiguous signs and commas. The counterfactual
period render is diagnostic only and never enters recognition.

The separate reference audit requires Poppler `pdftoppm` and the
previously downloaded, hash-checked `$E/jresv48n1p1_A1b.pdf`. It
renders page 25 without reading the text layer. The manually located
Table 24 region and printed 4+3 layout are specific to this reference.
Rows and decimal locations come from ink. Every template donor has
matching whole Vision and Tesseract readings and comes from outside
the two-row weighing being checked. Only after OCR and shape matching
are complete does scoring read the held labels. See
`$E/edition-check/review.md` and `audit.json`. The latter is for
review only, not a training set or a source of missing primary values.

## Source reread and punctuation

Retain all previous artifacts. Run from the macOS directory with
Poppler, Tesseract and the previous local Vision helper. No new model
weights are needed. Run these commands separately:

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/edition_recheck.py" --run --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/source_reread.py" --run --check
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/print_controls.py"
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/print_controls.py" --fresh --run
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Omit `--run` for replay. Both `--check` commands currently exit 1.
Both source-available control runs pass. The reduced-only comparator
(`coarse_controls.py` without `--run`) still exits 1.

The reference-only experiment uses the fixed Table 24 body on a new
9,600-pixel rendering and the earlier unthresholded raster. It requires
a compact observed point, the earlier split and leave-pair-out evidence,
two agreeing Vision views and a whole Tesseract match. An opposing
Tesseract view still blocks automatic acceptance. The paired transcript
in `$E/edition-check/pairs.md` is derived from the readings, not filled
from the labels. Review it together with `enlarged.png`, `recheck.json`
and the earlier `review.md`. Never use it for primary OCR.

The primary experiment uses only the hash-checked original paired PDFs.
It registers a 7,800-pixel render to the prior raster by page dimensions
and requires crop correlation >= .85. It checks previous supported
decimals for new tail evidence. On withheld cells, a new reading needs
an observed point, prior probe and split support, intact OCR agreement
and four matching new whole readings. An earlier competing fraction
also requires three separate same-grid shape donors. This is a distinct
source acquisition, not an edit to the old observations. Only real
paired pages can use the new render; simulated fades and pixelated
inputs never see the unmodified originals. Results and evidence:
`$E/print-check/checkpoint.json` and per-page audits.

For the synthetic two-resolution experiment the renderer retains the
ink immediately before reduction without additional random draws.
The test compares every reduced image with the original byte-for-byte.
Only the two images enter punctuation analysis. A tall component extending
below both digit groups at all three contrast cuts vetoes the reading.
Missing or inconclusive evidence is not a new verification. This does
not repair a period/comma collision when only the reduced image survives.

## Reference dispute and rescan controls

Keep the preceding inputs and checkpoints. Run commands separately.
For replay skip both training commands and omit `--run`. Weights stay
in the ignored experiment directory. Training uses random synthetic
strings, not reference crops. MPS retraining is not bit reproducible;
model hashes are recorded. The three reduced-control runs and lattice
review currently **exit 1**. Inspect the named failed methods rather
than treating a safe assisted path as a single-raster pass.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/counter_audit.py"
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_risk.py"
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/lattice_digits.py"
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reduced_controls.py" --run
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reduced_controls.py" --holdout --run
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reduced_controls.py" --confirm --run
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/lattice_review.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

- `edition-check/counter-audit.md` and JSON: keep both readings.
  Only a single changed digit with earlier shape, split, point and
  optical support qualifies. At 82%, 85% and 88% of the local white
  level, look for enclosed paper covering at least 1% of the tile.
  Exclude the disputed pair and require successful donor classification
  in both directions with each donor pair held out. This audit cannot
  supply a primary reading.
- `reduced-check/{controls,holdout,confirm}.json`: dark-core and
  learned vetoes see only reduced pixels. For the rescan comparison
  acquire nine synthetic grayscale frames on a known 3 by 3 phase
  grid, one third of a detector pixel apart. Each uses the original
  low-resolution dimensions before binarization. Do not synthesize
  a burst from one surviving scan. A detached leading dash at two
  darker cuts vetoes an unsigned reading. Track component edges only
  for inconclusive marks. The positive-only path withholds unknowns;
  the escalated path rechecks them on pre-sampling ink. Collision
  labels, truth and source images are never classifier inputs.
- `print-check/lattice-review.json`: replay every position before
  scoring proposals. Estimate detector spacing from bit transitions
  on the enlarged same-PDF raster. Split only at observed marks. Two
  line and three group readers supply local votes; a tie abstains.
  Reranking needs two full group matches and one unchanged group from
  the original decimal line. Compare drafts to labels only after
  inference. No cell literal, box or verification status is changed.

## Native-grid pair review

Use the preceding environment and frozen observations. Stage the four
public PDFs once. Only the first three were used for detector development.
The fourth was reserved to check the frozen rule. See
[physical-marks.json](physical-marks.json) for the pinned PDFs, page
numbers, supplied bands at a 1,150 pixel long edge, and punctuation labels.
Each string denotes the marks down one column, or one repeated mark;
`-` here means an integer control, not a printed minus.

```sh
NIST=https://nvlpubs.nist.gov/nistpubs/jres
M="$E/physical-marks"
curl -fsSL --create-dirs "$NIST/38/jresv38n5p465_A1b.pdf" -o "$M/jresv38n5p465_A1b.pdf"
curl -fsSL "$NIST/14/jresv14n4p487_A1b.pdf" -o "$M/jresv14n4p487_A1b.pdf"
curl -fsSL "$NIST/041/jresv41n1p69_A1b.pdf" -o "$M/jresv41n1p69_A1b.pdf"
curl -fsSL "$NIST/17/jresv17n3p401_A1b.pdf" -o "$M/jresv17n3p401_A1b.pdf"
```

Run separately. For replay skip training and omit `--run`. The strict
physical and paired checks currently exit 1. A complete review sheet
does not authorize indexing.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/physical_marks.py" --run --check
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/paired_witness.py" --run
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/lattice_digits.py" --rough
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/paired_refine.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

The physical test segments rows by aggregate ink, then compares the
entire mark's vertical extent with the two digit groups. A detached
tail can occupy the same columns as the comma head. Require at least
two compatible contrast cuts with overlapping positions. A conflicting
mark or lack of support across both scales is unknown. Inspect
`physical-marks/checkpoint.json` for all 303 slots, including integers.

The rough reader uses 160,000 random synthetic strips with varying
tilt, baselines, blur and local ink thresholds. It scored 1,263/2,048
on its separate synthetic typography probe. It is a review signal only.
The primary reranker compares integer strips across the same grid.
Exclude adjacent rows and allow only one vote per other pair. Require
at least four of the five nearest matches at similarity >= .85, and
local digit support for any changed prefix. No iteration: all matches
use the prior drafts. A fraction change needs at least two current
split readings and four total supports from the same crop. Explicit
commas and signs are never rewritten. For merged lines require an
observed point, another decimal line and three agreeing suffixes.

The independent pass interpolates the intact native grid without
altering spacing or supplying any proposed characters. It checks both
engines on two views; the original evidence gate never receives
neighbor or reranked values. See `print-check/native-witness.json`
and the post-scoring `print-check/paired-review.md` and JSON. Do not
use scored files or the archival transcript as inputs for a blind read.

## Third-reader checks

Use the native-grid, archival and physical artifacts above. This is
offline evaluation only. Stage the [English PP-OCRv5 ONNX model](https://huggingface.co/reyrodrigues/PP-OCRv5-Mobile-EN-ONNX)
and the fifth paper separately. Their SHA-256 digests are pinned in
`third_reader.py` and `tail_witness.py`. No weights are bundled.

```sh
curl -fsSL --create-dirs https://huggingface.co/reyrodrigues/PP-OCRv5-Mobile-EN-ONNX/resolve/main/en_PP-OCRv5_rec_mobile.onnx -o "$E/third-reader/en_PP-OCRv5_rec_mobile.onnx"
curl -fsSL "$NIST/9/jresv9n4p509_A2b.pdf" -o "$E/physical-marks/jresv9n4p509_A2b.pdf"
for set in primary archive fractions physical; do
  sandbox-exec -p "$OFFLINE" "$PY" -B "$S/third_reader.py" "$set" --run
done
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/archive_pairs.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/tail_witness.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Run these two strict checks separately. Both currently exit 1. Omit
`--run` for replay: the fifth document reuses its render but repeats
inference. The other sets recheck crop coordinates, shapes and hashes
before using stored reads.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/tail_witness.py" --fresh --run
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/primary_challenge.py"
```

The new reader uses the full model alphabet with greedy CTC decoding.
It receives no suggested text. Archival numbers need two identical
whole reads, all character scores at least 0.8 on one read and prior
corroboration. A prior conflict requires a separate counter decision.
Printed leaders need geometric support and no digits. Inspect
`edition-check/reference-pairs.md`. Never supply this to the primary
reader. Different renders of a page are not separate acquisitions.

The primary intact reads are scored separately. For development only,
compare single substitutions where four earlier readers produced at
least three different digits in one position. Require the closest
and pooled synthetic fits to agree across 4,000 and 12,000 layouts,
each with at least four times the original weight. These weights are
not probabilities. A competing whole decimal needs an observed point,
the same prefix, a Vision suffix match and two strong isolated suffix
reads. These rules were explored on the five known errors. Inspect
`print-check/challenge.md` and its JSON for the earlier drafts and
disagreements. The primary verification rule never receives these votes.

For missing commas, require two agreeing intact strings (ignoring
spacing immediately after the mark), both separator scores at least
0.95, and overlapping tail evidence at two lighter contrast cuts.
For dense rows the follow-up measures the baseline from full-height
components and requires at least two consistent overlapping marks.
The fifth page has 24 rows in nine supplied columns, rotated clockwise.
Use `physical-marks/corroborated.json` and `physical-marks/fresh-tail.json`.
Keep `counts` separate from `development`: the latter includes the
dense-row follow-up designed after inspecting the fifth page.

## Primary registration and scan confirmation

Requires the preceding challenge, physical and fresh-tail reports,
Ghostscript (tested with 10.07.1), the pinned primary PDF, the existing
OCR tools and the same offline sandbox. Stage the public scans first:

```sh
NIST=https://nvlpubs.nist.gov/nistpubs/jres
for doc in 5/jresv5n1p19_A2b 37/jresv37n2p123_A1b 44/jresv44n5p521_A1b \
  041/jresv41n6p615_a1b 048/jresv48n4p281_A1b 16/jresv16n2p105_a1b; do
  curl -fsSL "$NIST/$doc.pdf" -o "$E/physical-marks/${doc#*/}.pdf"
done
```

Run each command separately. Omit `--run` to replay. Registration
reuses saved Vision and Tesseract evidence on replay. The punctuation
checks reuse the page renders and repeat inference or verify cropped
evidence. The strict checks after registration currently exit 1;
continue through each to inspect its own incomplete cases.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/primary_register.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/primary_pairs.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_confirmation.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_recheck.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_spectra.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_conflicts.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_final.py" --run
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

**Primary-only inputs.** In the supplied extent of Table 24, the
continuous center column supplies the two-line row bands. The outer
cells must show a numeric body or a repeated leader, never a guessed
blank. Capture two intact optical views per body before opening the
embedded text. The register rejects incomplete occupancy, fragmented
literals, unstable column offsets and ambiguous assignments.

`print-check/primary-pairs.md` shows the three disagreements. The
JSON records the image draft and document-assisted proposal separately.
One fractional digit may change only on an unverified draft with a
matching prefix and point. The independent optical rule is unchanged.
Text-layer agreement is not evidence of pixel-only recovery. Do not
use these reports to train, seed or verify image-only OCR.

**Punctuation.** `physical-marks/confirmation.json` and `spectra.json`
retain the earlier first-test outcomes. The padded retry requires
identical digits and punctuation on three views, two separator scores
at least 0.95 and three aligned component detections. A strong
opposing read on both views vetoes a decision without reversing it.
An unknown comma requires two strong whole reads and a consistent
tail at three lighter cuts. `mark-recheck.json` and `conflicts.json`
are development replays. `final.json` contains only the final unseen
papers. Never change pinned thresholds or labels to pass an existing
holdout. Use new documents for the next independent test.

## Pixel-only and dense retry

Use the preceding real-scan artifacts, including conflicts and final.
Stage the two new papers before going offline:

```sh
for doc in 43/jresv43n1p37_A1b 46/jresv46n1p38_A1b; do
  curl -fsSL "$NIST/$doc.pdf" -o "$E/physical-marks/${doc#*/}.pdf"
done
```

Run separately. Omit `--run` on replay. All three checks currently
exit 1 because coverage or verification is incomplete.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/pixel_pairs.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/mark_rescue.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/dense_confirmation.py" --run
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

`print-check/pixel-only.json` contains unprompted Vision and Tesseract
views keyed by raster crop hash. The reader never invokes text
registration. A separate small baseline component is necessary but not
sufficient; the existing whole-cell evidence rule still decides.

`physical-marks/rescue.json` covers the six papers with outstanding
marks. For unknowns, group connected components by horizontal overlap
over 15 contrast cuts. Require a unique persistent location, four
supporting cuts and a two-thirds majority. Try padded point crops or
gamma-adjusted comma crops. Two intact readings must agree with scores
of at least 0.95 on the separator, one original literal must agree,
and parsed original digits must not conflict. These are correlated
views, not multiple acquisitions. `dense-confirmation.json` records
each stage on the two new scans, including intermediate losses.

## Whole-cell and stage checks

Requires the saved physical-mark, rescue and dense confirmation
reports above. Run in order, separately. The first two commands
exit 1 for incomplete optical results. Omit `--run` for replay.

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/pixel_pairs.py" --distance --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/whole_marks.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/reciprocal_review.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Only unknown marks including integers are retried. Both engines
must agree on both 60 and 48 pixel views, with the original Tesseract
floor and one matching earlier literal. Original digits must agree.
The review-only reciprocal check uses registered columns on a single
pinned page and tests whether the product interval includes 10,000.
Never infer a missing number or pass these readings to the image gate.
Inspect `physical-marks/whole-marks.json` and `physical-marks/reciprocal.json`.

To locate variation, run this diagnostic from desktop/macos:

```sh
swiftc -D SCAN_TRACE -j 8 -target arm64-apple-macosx14.0 PageLayout.swift PaperLayout.swift BM25.swift Verification.swift Citations.swift Workspace.swift Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift Narration.swift Research.swift Visualization.swift PaperTools.swift PaperDesk.swift experiments/p1-ocr/{VerifiedStream,MarkerReview,ViewerCitation,RawAudit}.swift PaperCheck.swift -o .build/930/scan-trace
.build/930/scan-trace --fresh-scans
```

Repeat in separate processes, optionally compiling with `-O`. Compare
TRACE by page: deskew angle, SHA-256 of visible thumbnail, preview
and final raster bytes (excluding row padding), then Vision top lines.
REOPEN hashes normalized words after the PDF round trip. Only
`-D SCAN_TRACE` builds emit these diagnostics.

## Fixed render and ink trials

Use the preceding compiler command twice, adding `-D FIXED_SCAN`
alongside `-D SCAN_TRACE`. Set the output to `.build/930/fixed-scan`
for debug and add `-O` with output `.build/930/fixed-scan-opt` for
optimized. The repeat check launches each twice with `--inward`.
It requires exact stage traces and no per-page losses relative to
one earlier 22-edit run. Default rounding is nearest; `--outward`
selects the other comparator. Limited to this scan harness.

```sh
"$PY" -B "$S/scan_repeat.py" .build/930/fixed-scan .build/930/fixed-scan-opt
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/ink_trials.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/jpeg_marks.py" --run
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

The first three commands currently exit 1. Run separately. Omit
`--run` to replay saved observations. The ink trial uses four new
views per engine for prerequisite checks and reserves two more for
confirmation. It reports eligibility, never promotes proposed values
or discards original evidence. The JPEG reader requires qpdf, the
hash-checked hydrocarbon PDF and the dense-confirmation boxes. It
decodes the original page image, not the text layer or contextual
proposals. Reports: `print-check/ink-trials.json` and
`physical-marks/jpeg-marks.json`.

## Source grid, microprint and glyphs

Rebuild both fixed binaries as above. The candidate is specific to
the 300 dpi scan fixtures. The repeat check compares two launches
per executable with per-page reference edit counts. The optical
checks exit 1 until every required position passes. Run separately.

```sh
"$PY" -B "$S/scan_repeat.py" --candidate .build/930/fixed-scan .build/930/fixed-scan-opt
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/microprint.py" --train
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/microprint.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/glyph_audit.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Skip training for replay. Training updates only `digit-probes/microprint.pt`.
The seven-position model has no punctuation output. Use
`print-check/microprint.json` for digit-only results and weight hash.
The glyph audit compares original-resolution grayscale crops
from the JPEG with nearby examples outside the final block. Allow
two pixels of translation; no resizing or column/value inference.
Require unanimous top five, correlation >= .97 and margin >= .025
in addition to a matching previous optical decision. Inspect
`physical-marks/glyph-audit.json` for crops, scores and donor indices.

## Shared digits and external rendering

Use the fixed binaries rebuilt from this revision. Download the following
PDFs under `$E/external` from https://nvlpubs.nist.gov/nistpubs/Legacy/
and rasterize with `pdftoppm -f N -l N -singlefile -r 300 -tiff -tiffcompression deflate input.pdf stem`
in that directory. PaperCheck pins the combined TIFF digest.

| Relative PDF | N | Stem |
| --- | ---: | --- |
| RPT/nbsreport4274.pdf | 8 | nbsreport4274 |
| MP/nbsmiscellaneouspub240.pdf | 9 | mp240p9 |
| SP/nbsspecialpublication305supp1.pdf | 8 | nbsspecialpublication305supp1 |

```sh
"$PY" -B "$S/scan_repeat.py" --candidate --external .build/930/fixed-scan .build/930/fixed-scan-opt
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/shared_digits.py"
env PYTHONPATH="$E/decoder-deps" sandbox-exec -p "$OFFLINE" "$PY" -B "$S/fusion.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/baseline_marks.py"
```

Skip shared_digits.py for replay. It trains on 100,000 synthetic strips
(927/2,048 exact on synthetic unseen fonts at epoch 12). Tested weight SHA256
465ff58f996081e7434bcf39d2bb16312f11281caf6158f480fd0d4aa21065c2.
Fusion requires the previous microprint weights, paired crop observations
and fraction reads. It recomputes the optical challenge before scoring,
writes print-check/fusion.json and exits 1 on remaining errors. It cannot
verify a literal. The baseline diagnostic measures descent at three
thresholds against the same local numeral baseline. It writes
physical-marks/baseline-marks.json, not a punctuation approval.

## Independent microfilm audit

Run after fusion.py. Obtain the two SIM issue JP2 bundles, not the OCR
text or NIST article mirrors. Frame SHA256 checks precede decoding.

```sh
mkdir -p "$E/external"
id=sim_united-states-national-bureau-of-standards-journal_1949-07_43_1
curl -fsSL "https://archive.org/download/$id/${id}_jp2.zip" -o "$E/external/sim0.zip"
id=sim_united-states-national-bureau-of-standards-journal_1952-01_48_1
curl -fsSL "https://archive.org/download/$id/${id}_jp2.zip" -o "$E/external/sim1.zip"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/microfilm.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/microfilm.py"
```

Run separately; both currently exit 1. The first captures live reads
in external/film-reads.json; the second checks crop identities and
replays. Both produce external/film-audit.json. Fixed table geometry on
frames 0042 and 0024, not general page detection. Microfilm predictions
precede the comparison with the primary and reference. Two views per
engine are stability checks. A comma may support digits but cannot
establish a point. The four-read comparison is separate from the original
source gate. Never feed this report to the primary reader or index.

## Restored film and separator review

Requires the preceding microfilm artifacts. Stage the isolated English
weights and Tesseract TSV configuration once. Do not replace system data.

```sh
curl -fsSL https://raw.githubusercontent.com/tesseract-ocr/tessdata_best/main/eng.traineddata -o "$E/external/eng.traineddata"
ln -s /opt/homebrew/share/tessdata/configs "$E/external/configs"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/film_restore.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/film_restore.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/film_separator.py"
```

Run separately. Both restoration commands intentionally exit 1 while
incomplete. Capture checks the model digest; replay verifies restored
crop hashes. See external/film-confirm.json and film-review.json. Fixed
views use scales 2.2 and 2.35 after 18 Richardson-Lucy iterations. Two
additional Tesseract scales can veto conflicting readings but cannot
fill a missing fixed view for acceptance. Retry counts are diagnostic.
The separator comparison saves external/separator-review.json using
native film pixels and JPEG pixels only, without OCR text or units.

## Paired film confirmation

Stage the restored film inputs above and the Homebrew English weights at
/opt/homebrew/share/tessdata/eng.traineddata. Both weight hashes are
pinned in film_paired.py. Run from the macOS directory:

```sh
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/film_paired.py" --run
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/film_paired.py"
"$PY" -B -m unittest discover -s "$S" -p 'test_*.py'
```

Capture uses fresh Vision observations and separate Tesseract processes
per crop. Both profiles see every cell, with four pixels of paper before
resampling and no second border. The first two views of each profile are
mandatory as a pair; neither splicing nor a retry can verify a value.
The two weight sets are not independent engines. The prior fixed result
is retained only absent a new confident contradiction. Earlier conflicts
are recorded separately. The combined check scores against the frozen
reference after recognition. Inspect external/paired-film-review.json
for the per-cell evidence and external/paired-film-tight-*.json for raw
confidence scores. The capture replaces these local reports. No scan
or model data belongs in Git.
