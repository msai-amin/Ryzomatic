# Ryzomatic macOS 0.9.3.2 (24)

**Test candidates only.** Promotion is blocked. Strict Academic Mode 2.9
is an opt-in English-first preview; 2.6 is still the default. No new base
model. Back up your library and quit the other edition before switching.
Ad-hoc signed for Apple Silicon, not notarized.

## Paired results

| Metric | Standard | Research Pro | Target |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,116 (74.4%) | 1,188 (79.2%) | 75% / 85% |
| Answerable attempts | 1,270 | 1,312 | No losses |
| Correct refusals / 1,500 | 1,424 (94.93%) | 1,410 (94%) | 98% |
| False accepts | 76 | 90 | At most 30 |
| Prior three-reader agreement errors | n/a | 26 | At most 10 Pro |
| Returned spans present | 1,346/1,346 | 1,402/1,402 | 100% |
| SciQ | 202/250 | 213/250 | 220/250 |
| QASPER | 51/250 | 59/250 | 125/250 |
| SciFact | 119/188 | 119/188 | 80% |
| Calibration error | 3.245% | 2.035% | At most 2% |
| Exact at confidence >= 0.9 | 343/363 | 656/692 | 97% |

M1: Pro recovered all four 2.8 SciQ losses. A conflicting rewritten claim
can now be overridden for strong scientific spans confirmed in isolation
and by a peer or explicit substitution. Possible effects remain qualified
in the audit. This does not establish general scientific reliability.

M2-M3: [Standard](results932-std.csv) gained one exact answer;
[Pro](results932-pro.csv) retained its exact set versus 0.9.3.1. Each
edition removed five false accepts without losing a correct refusal or
answerable attempt. Against 0.9.3.0 Pro gained four exact answers and
still lost two. Local checks cover limited English contrasts, including
chemical subscripts, direction, spatial relations and measurement type.
These are diagnostic replays, not blind tests. Failures informed changes.

M4-M6: [Standard](science932-std.csv) and [Pro](science932-pro.csv) use
provided scientific evidence, not retrieval from whole papers. SciFact
uses labeled claims, QASPER and SciQ use extractive subsets. QASPER gained
one Pro answer. Isolated sentence and surrounding context checks constrain
alternative spans. A second reader runs on demand; replay uses cached peer
outputs. Same-book complementary evidence can affect ranking but cannot
certify another source. This multi-passage behavior is not measured by
single-passage scores.

M7: Beta calibration includes answerability fitted on held-out development
groups by domain. The numeric calibration samples are small. Ten-bin
returned-answer ECE improved on Pro but regressed on Standard. Do not use
confidence as a substitute for checking the source.

## Validation

M8-M10: Both mounted images passed disk checksum, code signature,
evaluation manifest and 266 arm64 Manim dependency checks. With external
network access blocked, both passed OCR, searchable PDF, figure and chapter
extraction, version comparison, grid anchors, recovery, EPUB, native preview,
cancellation, figure animation and three 720p Manim exports.

Both signed apps completed 20/20 mounted launch and external quit cycles
(ten first-home and ten repeat), saving both JSON files without fallback.
First-home / repeat medians: Standard 0.296 / 0.302 s, Pro 0.299 / 0.292 s.
Median external quit after UI settle: 60 / 76 ms. These are warm-cache
observations. Three additional 1,000-document cycles per edition preserved
IDs and notes without the prior reentrant table warning. The lazy sidebar
still needs manual keyboard and accessibility review.

Both editions answered and located both reference questions in the small
library and in the cached 100-paper library (2,751 pages). The location
check fell from 200/200 to 199/200 on each, below the no-regression target.
The harness counts first and middle passage probes; it does not report
which check failed. The two probes per paper are not human relevance labels.

The default offline suites verified 11,685 / 11,693 resources. Both
passed Llama 3.2 1B and Pro also passed Qwen3 8B (two traceable answers
each). Both completed four recovery steps with no orphaned processes.

58 Python tests passed across six verifier suites. Switching the packaged
workers from 2.9 to 2.8 and back restored the original confidence in both
editions. The native strict fixture still prints its original 2.7 label;
the harness passes strictAcademic29 for strict and PDF tests.

Independent certification is unavailable: 9,500 blind text items and 500
reviewed PDF labels have not been supplied. PDF locations are not 200
independently graded answers. OS-cold startup and 500 clean shutdowns per
edition remain unverified. No stable release.

## Reproduction

From desktop/macos use the packaged Python with -IB (PY), prior frozen
inputs, local ONNX assets and cached offline dependencies. For each EDITION
(std or pro), run:

    PY fit932.py EDITION
    PY score928.py EDITION --932
    PY measure.py .build/921 science EDITION --932

These replace the candidate profiles and CSVs. Run test925.py through
test928.py (with --offline for 928), test931.py and test932.py. Build
with build.sh and build-paper-checks.sh. Use offline-dmg.sh Standard
or Research-Pro with --reuse-app and MANIM_BUNDLE set to the local runtime.
Stage the new suite and isolated paper fixtures under .build/932 as in
[0.9.3.1](ACCEPTANCE-0.9.3.1.md). Run check932.py EDITION APP MODE
for repeat, library, strict, small, corpus and offline; shutdown and
independent require a dedicated session and completed labels respectively.
Run release932.py; nonzero is expected.

## Disk images

- Standard: 3,086,757,662 bytes, SHA-256
  `6a2e5aa413863878ec31d7c6ea8a393db51498228ef10f4ee30272efcc271b77`
- Research Pro: 8,184,508,554 bytes, SHA-256
  `6e2c1d198d463bf827f8384f73ffe28f87ca82e38835e0aae2d4018273dd10e1`
