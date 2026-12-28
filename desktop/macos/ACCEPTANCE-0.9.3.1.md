# Ryzomatic macOS 0.9.3.1 (23) acceptance

**Test candidates only, promotion blocked.** Apple Silicon, ad-hoc signed,
not notarized. Strict 2.8 is opt-in; the existing 2.6 default and 2.7
verifier remain available. Back up the library and quit the other edition
before switching. Try the local app copy, not the app on a compressed volume.

## Results

| Test | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,115 (74.33%) | 1,188 (79.20%) | 75% / 85%, fail |
| Answerable attempts | 1,270 (84.67%) | 1,312 (87.47%) | No loss, pass |
| Correct refusals / 1,500 | 1,419 (94.60%) | 1,405 (93.67%) | 98%, fail |
| False accepts | 81 | 95 | At most 30, fail |
| Returned spans present | 1,351/1,351 | 1,407/1,407 | 100%, pass |
| SciFact | 119/188 (63.30%) | 119/188 (63.30%) | 80%, fail |
| QASPER | 51/250 (20.40%) | 58/250 (23.20%) | 50%, fail |
| SciQ | 201/250 (80.40%) | 209/250 (83.60%) | 88%, fail |
| Returned-answer calibration error | 3.13% | 2.17% | At most 2%, fail |
| Small library answers + location | 2/2 | 2/2 | Both pass |
| 100-paper answers + location | 2/2 | 2/2 | Both pass |
| Full suite source locations | 200/200 | 200/200 | At least 99.5%, pass |
| First / repeat staged local window | 0.459 / 0.272 s | 0.343 / 0.274 s | One pair each, not OS-cold |
| Mounted first and repeat cycles | 19/20 | 19/20 | No timeout, fail |
| Mounted repeat-home median | 0.345 s | 0.263 s | 0.8 s, median only |
| Populated library saves | 3/3 | 3/3 | 1,000 IDs and notes, warning |
| Independent certification | Missing | Missing | 9,500 text + 500 reviewed PDF |

M1-M3: [Standard](results931-std.csv) and [Pro](results931-pro.csv) replay
the same 3,000 IDs, supplied passages, frozen proposals and reader outputs
as [0.9.3.0](ACCEPTANCE-0.9.3.0.md) with live verifier inference. Up to five
literal alternatives are scored. Replacement requires a positive margin,
a quality advantage and agreement with both the draft and peer reader.
Pro loads the second reader on demand for disputed spans and low-quality,
low-margin cases. Explicit group, location and quantity qualifiers can
invalidate even consensus answers. These are limited English checks.
Standard retained its exact set. Pro gained four and lost two exact answers.
Neither edition changed its set of refusals on unanswerables. All 78 shared
errors and 30 prior three-way Pro false accepts remain. Do not promote.
No new large generator was installed or independently compared.

M4-M5: [Standard science](science931-std.csv) and [Pro science](science931-pro.csv)
use 2.8 with the historical supplied evidence tasks, not leaderboard scores.
Conflicting sentence and passage votes can produce an abstention. Ranker
relevance can recover directional claims from neutral results. These changes
do not provide general statistical reasoning. Compared with the prior 2.6
science measurements, both gained one SciFact item, Standard gained three
QASPER and five SciQ items, and Pro lost four SciQ items. Live 2.8 retrieval
can include complementary chunks on the same or adjacent pages, still
subject to chapter limits. This is not unrestricted multi-hop synthesis.

M6: in each mounted app's runtime the same two questions about Transformer
and BERT scores returned the expected values and source highlights both in
the two-paper library (previously 1/2 Standard and 0/2 Pro) and with 100
papers. The prebuilt 2,751-page index had 200/200 matching passage offsets
and visible boxes; the full checks repeated that result. All four tests used
the 2.8 selector. Two questions do not establish general QA accuracy.

The PDF fixture exercises page rotation metadata, a value spanning
two columns, a missing middle cell and repeated numbers. Merged values
remain source-linked but do not receive individual column labels. Ranking
uses table labels and OCR confidence. Ambiguous repeated answer locations
are withheld. Figure cropping uses preceding text as a possible boundary.
These are not validations against hand-labeled tables or crops.

M7: fit931.py trains domain-specific span weights on historical development
and science training inputs. Beta calibration uses returned answers on held
groups (general/numeric/science: 231/27/64 Standard, 243/31/66 Pro).
Small samples, especially numerical, limit confidence. ECE uses ten
equal-width bins of returned predictions. The replay was used for diagnosis
and is not independent. An earlier trial with broader recovery was rejected
after introducing 21 Standard false accepts and losing eight net Pro exact
answers. The final rerun used the checked-in profiles.

M8: delay restoration of selection until after library rows load, and defer
background indexing. The first mounted launch of each app exceeded the
20-second window deadline and required fallback termination. Standard saved
both files, Pro did not save the disposable profile and exited 15. A later
Pro repeat took 11.01 seconds. Launch checks overlapped disk verification
and indexing; the cause is not isolated. All six populated runs logged the
previous NSTableView reentrant delegate warning. No cold-start certification
or new 500-cycle shutdown endurance run. No test targeted the live library.

M9: release931.py fails on missing independent inputs, inadequate score,
lost prior exact results, lifecycle failures or missing required logs. The
review directory has no completed PDF labels or independent text set.
The test harness does not generate human approvals or fill missing scores.

M10: both images passed hdiutil verification, mounted read-only, passed
strict app signature and 266 native arm64 dependency checks, and verified
12 evaluation file checksums each. With all sockets denied and developer
runtime paths blocked, both passed PDF Studio, OCR, EPUB, source integrity,
three formula animations and the figure animation. Model tests permit
loopback and Unix sockets only. All 51 Python verifier checks and the
native synthetic restoration and evidence suite passed.

| Image | Bytes | SHA-256 |
| --- | ---: | --- |
| Ryzomatic-0.9.3.1-Standard-arm64-offline-rc.dmg | 3,086,687,233 | `06af8f5a47d837d12aa4a22a99557301ef0eba87177083438de14974a972a5a3` |
| Ryzomatic-0.9.3.1-Research-Pro-arm64-offline-rc.dmg | 8,184,766,703 | `e885833353a078ac03e4ecf9061c05cc8cae96c51fe6b0eff2218952d7c2ff0a` |

## Reproduction

Use desktop/macos in a disposable worktree. See [earlier prerequisites](TESTING-928.md).
PY denotes the bundled Piper interpreter with -IB. With the frozen historical
inputs present, run `PY fit931.py` only to refit. Run `PY score928.py std --931`
and `PY measure.py .build/921 science std --931` for each of std and pro.
These replace the candidate CSVs. Run `PY test931.py`, the previous verifier
tests and `bash build-paper-checks.sh`. Copy .build/930/suite to .build/931/suite.
Place the 100 PDFs in .build/931/.build/927/papers and the two individual
references under .build/931/.build/922. Run the suite with --index-corpus
from .build/931. Follow the [offline build instructions](README.md).

With each image mounted, run `bash test-visual-bundle.sh "$app" .build/930/visual .build/930/paper`.
Run `PY check931.py std "$app" MODE` with repeat, library, strict, small,
corpus and offline in succession, then repeat for pro. Mode independent
requires the reviewed and frozen inputs from [the independent protocol](TESTING-927.md).
Use `PY release931.py` to evaluate; nonzero is expected. The strict
fixture retains the historical 2.7 console label, but the 2.8 preference
is enabled by the runner. The full offline smoke workflow uses the
default policy, not the 2.8-only PDF benchmark.
