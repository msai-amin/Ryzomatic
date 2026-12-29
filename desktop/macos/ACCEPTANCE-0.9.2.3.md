# Ryzomatic 0.9.2.3 (16) test candidate

**Hold production release.** The new policy recovered answers but missed both
exact-match and refusal thresholds. No public release or notarization.

## Frozen comparison

[Question IDs](questions923.json) were frozen before changing arbitration.
## Offline and PDF checks

With external network traffic blocked, both offline smoke runners exited zero
and left no workers. Verified 5,863 / 5,872 resources, 5/5 adversarial
regressions, two-document fixture, model management, recovery and replay of
four steps and 11 passages, OCR, TTS and export. Peak sampled test-process
RSS 2.04 / 8.33 GiB, not a GPU or system-memory measurement. Offline code and
resources were exercised by the test runner separately from GUI launch tests.

The [arXiv fixture selection](papers923.sh) covered computing, cosmology,
physics and statistics. All 50 papers indexed (1,440 pages), with one initial
passage located per paper. This is **not** accuracy on 50 graded papers.
Only two manually checked questions were scored against the entire index.
Both editions located the correct 28.4 BLEU excerpt from
[Attention Is All You Need](https://arxiv.org/pdf/1706.03762). Neither
returned and located the expected 80.5 GLUE score from
[BERT](https://arxiv.org/pdf/1810.04805). Standard abstained, Pro selected
an incorrect span and failed the location check. The 100% supplied-context
trace result above does not generalize to this PDF workflow. The local
release gate exited nonzero, including both PDF checks.

SHA-256: `044d7a80ca3d4127938365addc695941d2475203ab65150ce93a6499c4041840`.
Exclude all 2,100 previously sampled IDs, then take 500 questions from each
answerability group by seeded hash order from [SQuAD 2.0 development](https://rajpurkar.github.io/SQuAD-explorer/).
New IDs, reused paragraphs; not training-disjoint. Internal, not a third-party audit.
Re-evaluate 0.9.2.1, 0.9.2.2 and 0.9.2.3 decisions using identical saved generator
proposals and supplied passage. The live path examines up to four passages.
Retrieval is a separate experiment on 1,204 paragraphs; rank zero means missed.
[Standard rows](results923-std.csv) · [Pro rows](results923-pro.csv) · [Ranks](retrieval923.json)

| Gate | Standard | Pro | Target |
| --- | ---: | ---: | ---: |
| Recall@10 | 484/500 | 484/500 | 98% |
| 0.9.2.1 exact | 322 | 328 | comparison |
| 0.9.2.2 exact | 262 | 305 | comparison |
| 0.9.2.3 exact | 316/500 (63.2%) | 371/500 (74.2%) | 70% / 80% |
| Unanswerable refusal | 453/500 (90.6%) | 479/500 (95.8%) | 97% |
| Answerable questions attempted | 360/500 | 403/500 | no regression |
| Context trace | 407/407 | 424/424 | 100% |
| Returned span ECE | 5.10% | 5.95% | <=5% |
| SciFact | 70/188 | 70/188 | 75% |
| QASPER | 15/100 | 15/100 | 40% |
| SciQ | 73/100 | 78/100 | 80% |

Pro gained 66 exact answers over 0.9.2.2 but lost 12 correct refusals. Standard
gained 54 exact answers over 0.9.2.2 and lost 6 against 0.9.2.1. Its answerable
coverage fell from 378 to 360 relative to 0.9.2.1. A literal match does not imply
correct interpretation or navigable citations in unrelated real PDFs.

## Arbitration and calibration

- Preserve generator and reader alternatives, retry disagreement on a matching
  sentence, soften indirect NLI vetoes, account for rank, check close competing
  spans and flag corroboration. The expanded answer is extractive, not free-form.
  Distinct passage positions may come from one book, not independent authors.
- Verified/Supported/Insufficient counts: Standard 26/381/593, Pro 294/130/576.
  Ambiguous and Contradicted exercised on controlled cases, not observed in
  this single-passage sample. Negation, relationships and claim splitting are
  English heuristics. No claim that all false premises can be detected.
- Fit each calibration table on previous-round data. Compare temperature
  scaling and pool-adjacent-violators isotonic regression by Brier score on a
  seeded quarter split, then refit. Span accuracy: temperature vs isotonic
  0.1113 vs 0.1150 Standard, 0.1072 vs 0.1065 Pro. Temperature selected for
  answerability and relevance; isotonic for entailment and opposition.
  Relevance uses neighboring paragraphs as approximate negatives. NLI uses
  labeled proof and mismatched claims. These estimates are separate proxies,
  not a joint probability. ECE uses ten equal-width bins of returned spans.
- Coverage / precision on all 1,000 prompts, filtering returned answers only:
  Standard 40.7/77.6% unfiltered, 33.7/82.5% at 0.6, 24.6/85.8% at 0.8,
  13.3/89.5% at 0.9. Pro 42.4/87.5%, 38.6/92.0%, 30.8/94.8%, 27.5/94.2%.
  These are diagnostics; no threshold was retuned on the frozen set.
- Scientific audit: small DeBERTa NLI plus logistic features fitted on SciFact
  training proofs (negation, direction, overlap and NLI). Dev argmax matched
  70 vs 64 for raw NLI. UI decisions also require sufficient confidence.
  This is a local derived model, not a new licensed third-party checkpoint.
  [Standard science](science923-std.csv) · [Pro science](science923-pro.csv).
  Same supplied-evidence subsets and caveats as [0.9.2.2](ACCEPTANCE-0.9.2.2.md).

## Generator screening

Twenty development prompts per model, 10 answerable and 10 missing. Raw
generator only; 96-token budget, exact span required. Elapsed includes load
and inference under concurrent workload. Ollama-reported resident model bytes,
not process peak. Thermal state peaked at fair in each short run. Not a
sustained battery, thermal or large-model reliability test.

| Model | Exact | Refusals | Seconds | Loaded GB |
| --- | ---: | ---: | ---: | ---: |
| Llama 3.2 1B | 0 | 10 | 3.19 | 1.72 |
| Qwen3 1.7B | 5 | 7 | 6.33 | 1.97 |
| Gemma3 4B | 5 | 3 | 9.49 | 2.47 |
| Qwen3 8B | 7 | 8 | 13.29 | 5.67 |
| Qwen3 14B | 5 | 7 | 32.16 | 10.31 |
| Llama 3.1 8B | 4 | 5 | 13.96 | 5.80 |

No substitution: no candidate demonstrated a full-policy gain on this small
screen. Keep Llama 3.2 1B and add Qwen3 8B in Pro. The four trial models, PDFs
and benchmark questions are not bundled.

## Reproduction

Use isolated test directories, not the live library. From desktop/macos:

1. Retain 0.9.2.1 and 0.9.2.2 evaluation inputs per their scorecards. Put
   dev-v2.0.json in .build/923/data, link .build/923/Offline to the previous
   Pro Offline resources, and run python3 freeze923.py. Use Python from
   Offline/Piper/runtime/bin/python with -IB for model scripts.
2. Compile the README smoke source list replacing Smoke.swift and Acceptance.swift
   with Evaluation.swift into .build/923/eval. Run it with .build/923/data
   --frozen, then --frozen --retrieval. Do not reuse partial proposals with a
   changed model. Trial only: bash models923.sh, merge its trial/ tree and Pro
   model files in the isolated TrialServer cache, then --calibration --trial.
3. For retraining only, run fit923.py for std and pro, then science923.py.
   Use the committed tables to reproduce released decisions. Run score923.py
   for each edition, and measure.py .build/921 science with the edition suffix.
   Run test923.py for deterministic checks.
4. Run bash papers923.sh and build .build/923/smoke and .build/923/launch
   (LaunchCheck.swift). Use --index-corpus before offline tests. Copy installed
   test apps to .build/923/installed; place smoke beside a link named Offline
   in stdtest/ and protest/ as in 0.9.2.2. Run python3 release923.py with
   edition and launch or offline, never both modes at once for one edition.
   Run python3 release923.py without arguments for the local gate.
5. Release checks enforce observed accuracy, answerable coverage and literal
   provenance, science thresholds, startup and shutdown, orphan checks, PDF
   locations, replay and sampled process RSS ceilings (12/20 GiB). These are
   local tests, not a GitHub publishing rule. A missing result blocks promotion.

## Package and lifecycle

Apple M5 Pro. Both corrected images passed read-only CRC and strict ARM64
signature checks. Executable, Info.plist and signed resource inventory compared
byte-for-byte against the launch test installs. The same staged resources were
reused when replacing the executable for the shutdown fix. The standalone icon
rebuild reported an invalid iconset; the signed images retain the icon from
the successful full package builds. No user application or library was replaced.

| Final sequence | Standard | Research Pro |
| --- | ---: | ---: |
| Window + library lock | 100/100 | 100/100 |
| Median / max seconds | 0.921 / 1.140 | 0.915 / 1.016 |
| Parseable library and workspace JSON after exit | 100 | 100 |
| Exit status zero | 100 | 100 |
| Application requests requiring signal fallback | 11/11 | 11/11 |
| Residual test processes | 0 | 0 |

These are repeated starts from disposable homes, not cold disk or populated
library timings. The edition sequences overlapped. Earlier uncorrected builds
timed out and required forced termination. For each corrected edition 89 runs
requested SIGTERM directly, 11 fell back to it after an application quit request.
The signal handler saves and stops workers before exiting. No SIGKILL needed
on the final builds. Command-Q and Command-W were not sent because event access
was unavailable. This does **not** establish normal interactive quit behavior.
WorkerCheck independently stopped three live children and rejected late starts.
Separate 1,000-document checks passed restore, interrupted writes, lock, cache
repair and mutation tests. Six new decision tests and four prior tests passed.

## Offline and PDF checks

With external network traffic blocked, both offline smoke runners exited zero
and left no workers. Verified 5,863 / 5,872 resources, 5/5 adversarial
regressions, two-document fixture, model management, recovery and replay of
four steps and 11 passages, OCR, TTS and export. Peak sampled test-process
RSS 2.04 / 8.33 GiB, not a GPU or system-memory measurement. Offline code and
resources were exercised by the test runner separately from GUI launch tests.

The [arXiv fixture selection](papers923.sh) covered computing, cosmology,
physics and statistics. All 50 papers indexed (1,440 pages), with one initial
passage located per paper. This is **not** accuracy on 50 graded papers.
Only two manually checked questions were scored against the entire index.
Both editions located the correct 28.4 BLEU excerpt from
[Attention Is All You Need](https://arxiv.org/pdf/1706.03762). Neither
returned and located the expected 80.5 GLUE score from
[BERT](https://arxiv.org/pdf/1810.04805). Standard abstained, Pro selected
an incorrect span and failed the location check. The 100% supplied-context
trace result above does not generalize to this PDF workflow. The local
release gate exited nonzero, including both PDF checks.

SHA-256:

    4175e74e06c68694b6ce52861b62175b36e944d25259a95abb7885188b6fd3e6  Ryzomatic-0.9.2.3-Standard-arm64-offline.dmg
    442d49cb671e5d556f4dcdea7b54ce3dc6ca2b5e3922295baf399550e0de12c7  Ryzomatic-0.9.2.3-Research-Pro-arm64-offline.dmg
