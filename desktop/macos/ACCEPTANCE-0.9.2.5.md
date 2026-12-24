# Ryzomatic 0.9.2.5 (18) | macOS arm64

**Hold production release.** Internal, offline test builds. Neither is notarized or published.
See [reproduction instructions](TESTING-925.md). Results are engineering checks, not an independent audit.

## Paired evaluation

[3,000 frozen question IDs](questions925.json) from [SQuAD 2.0 development](https://rajpurkar.github.io/SQuAD-explorer/).
Exclude 5,100 prior IDs. Paragraphs and documents can recur. The same supplied context and saved
generator proposals are used for each decision policy. This is not full end-to-end retrieval QA.
[Standard rows](results925-std.csv) · [Pro rows](results925-pro.csv) · [Reliability](reliability925.html).

| Metric | Standard | Research Pro | Gate |
| --- | ---: | ---: | ---: |
| 924 exact / 1,500 | 912 | 1,065 | comparison |
| 925 exact / 1,500 | 910 (60.67%) | 1,069 (71.27%) | 75% / 85% |
| Answerable attempted (924) | 1,060 (1,062) | 1,174 (1,162) | no regression |
| Unanswerable refused (924) | 1,319 (1,317) | 1,426 (1,427) | 1,470 |
| Returned spans found | 1,241/1,241 | 1,248/1,248 | 100% |
| ECE, 10 bins | 4.64% | 4.61% | at most 2% |
| Precision at confidence 0.9 | 164/182 | 781/841 | 97% |
| Shared Recall@1 / 5 / 10 | 89.87% / 97.40% / 98.13% | same | 85% / 98% / 99.5% |

The local gate exited 1. Pro recovered four correct answers over 924 but
remained 21 below the 923 policy. Standard lost two correct answers.
Unanswerable refusal is a proxy, not a separate human false-premise evaluation.
Do not use this sample to select future thresholds.

## Milestones and limitations

1. **Exact answers.** Compare up to ten candidates, retry weak decisions on the most relevant
   sentence, validate common question types and choose shorter equivalent literal alternatives.
   Limited normalization, not general date, abbreviation or unit conversion.
2. **Strict Academic Mode 2.4.** Premise checks before generation, plus a Corrected outcome
   for unambiguous subject/object reversals. Requires literal corroboration in two distinct
   book IDs. This cannot establish publication independence. Correction accuracy is not measured
   by the SQuAD refusal rate. Other detected premise failures abstain.
3. **Science.** Reweight neutral evidence by claim overlap; retain uncertainty on weak matches.
   Scientific claim decomposition and manuscript warnings remain heuristic. Both readers scored
   81/188 (43.1%) on SciFact with annotated proof, below 80%. On supplied single-span QASPER
   evidence: 37/250 and 38/250 (target 50%). SciQ extractive subset: 188/250 and 205/250
   (target 85%). The latter two samples include previous prompts. No independent 500-claim set.
   [Standard](science925-std.csv) · [Pro](science925-pro.csv).
4. **Model selection.** [Six cached generators and two readers](trials925.csv) on 20 matched
   development prompts. Standard tied across generators, Pro tied on five; no clear reason to
   replace Llama 3.2 1B or Qwen3 8B. Cached timings, warm verifier caches and cumulative memory
   are not comparable end-to-end energy benchmarks. No broad new embedding/reranker trials.
5. **PDFs.** 100 papers, 2,751 pages. Added unique answer selection, ambiguous offset rejection
   and footnote segmentation. Both offline runs located 199/200 sampled passages (index run:
   200/200). Both answered and located [BLEU 28.4](https://arxiv.org/pdf/1706.03762)
   and [GLUE 80.5](https://arxiv.org/pdf/1810.04805). Only two reviewed prompts.
   The [198 remaining review slots](review925.json) need human labels. No 95% correctness
   or 99% location claim on reviewed questions. Cell extraction and cross-version repair
   are not general solutions; changed files require reindexing.
6. **Retrieval.** Cached passage terms, scientific alias expansion and duplicate suppression
   on top of lexical, semantic, section and cross-encoder ranking. [Ranks](retrieval925.json)
   are from a separate plain-text experiment. Zero denotes a miss.
7. **Confidence.** Historical 924 responses split into fit, validation and diagnostic subsets.
   Compared temperature, isotonic and beta calibration. Standard selected isotonic; Pro selected
   identity. Wide conformal residuals do not certify individual predictions. The in-app chart
   contrasts historical calibration with current confidence counts, not user-library accuracy.
8. **Startup.** Deferred synthesizer initialization and asynchronous workspace restore.
   [Instrumented first-window measurements](lifecycle925.csv) under concurrent workloads:
   median 1.927 / 1.883 seconds and observed p95 2.120 / 2.159 seconds. Two Pro attempts
   had no window before timeout. These are not clean cold/warm benchmarks. Separate signed
   app first-window observations: 1.686 and 1.440 s Standard, 1.674 and 1.657 s Pro.
9. **Shutdown.** Idle exits run synchronously; active worker cleanup runs off the main thread.
   Instrumented app executables in prior resource trees, onboarding skipped: 196/200 and
   188/200 clean. Four Standard Command-W fallbacks. Pro had two launch timeouts plus ten
   other Command-W fallbacks. Median successful quit 0.440 / 0.437 s. Instrumented tests
   using new assets during inference, narration, export, OCR and indexing: Standard 4/5 twice
   (narration with Command-W), Pro 3/5 then 5/5. Both unmodified staged apps passed 2/2
   external termination checks without fallback. No monitored orphans. Dock and active-work
   routes on unmodified binaries remain unverified. Journal recovery, child cleanup, ambiguous
   quote rejection and 1,000-book restoration passed.
10. **Gates.** Each edition passed 1,000 templated premise checks, 300 numeric checks and
    200 two-source selections. These are not independent adversarial labels or synthesis tests.
    Both classified 295/312 mismatched pairs as neutral. Do not count these as gold claims.
    [Standard](controls925-std.csv) · [Pro](controls925-pro.csv). The planned independent
    5,700-case suite is incomplete. Missing artifacts block promotion.

## Packaging

External connections blocked during offline smoke tests, local loopback permitted.
Verified 5,867 / 5,876 resources, narration, audiobook export, local model responses,
OCR, citation exchange and recovery. Both smoke runners exited zero. Sampled process
RSS 1.95 / 7.83 GiB, not total GPU memory. Read-only DMGs verified with hdiutil.
Both arm64 app signatures passed strict ad-hoc verification. Executables, Info.plists
and CodeResources matched tested staging copies. Evaluation checksums matched.
Final image hashes and completed-run reports necessarily live outside the DMGs.

| Offline DMG | SHA-256 |
| --- | --- |
| Standard | `dd158f6eb5511db5c43f22e94652fbcc1a9f2b3284f48a19deaf52218060d012` |
| Research Pro | `6cd126661c4b17faf498e097bd8586ad8243311021157208f2132ab16588d647` |
