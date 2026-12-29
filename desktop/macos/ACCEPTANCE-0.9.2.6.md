# Ryzomatic 0.9.2.6 (19) | macOS arm64

**Do not promote.** Offline engineering builds, ad-hoc signed, not notarized or published.
The [release gate](release926.py) exited 1. Both readers lost correct answers vs 0.9.2.5.
Command-W and first launch are not reliable enough. Both editions use the same library.
Use a backup and quit one edition before opening the other. [Reproduction steps](TESTING-926.md).

## Frozen evaluation

[3,000 new question IDs](questions926.json) from SQuAD v2 development, excluding 8,100
prior IDs. SHA-256: `4bfb7955876d62216b7697fbf24f8756565166780898e15dcf8bef84f4c6cb6c`.
These are question-disjoint, not document-disjoint. Each policy saw the same supplied
passage and per-edition cached generator proposal. This compares decision policies,
not full-library retrieval or independent model generalization.
[Standard](results926-std.csv) | [Research Pro](results926-pro.csv) |
[Confidence charts](reliability926.html) | [Paired differences](intervals926.csv).

| Metric | Standard | Research Pro | Acceptance |
| --- | ---: | ---: | ---: |
| 923 / 924 / 925 exact of 1,500 | 939 / 938 / 934 | 1,109 / 1,081 / 1,091 | comparison |
| 926 exact of 1,500 | 797 (53.13%) | 1,044 (69.60%) | 75% / 85% |
| Answerable attempted (925) | 863 (1,046) | 1,170 (1,187) | no loss |
| Unanswerable refused of 1,500 (925) | 1,421 (1,340) | 1,425 (1,417) | 1,470 |
| Returned answers in passage | 942/942 | 1,245/1,245 | 100% |
| Expected calibration error | 2.08% | 4.61% | at most 2% |
| Precision at 0.90 confidence | 185/197 (93.91%) | 649/717 (90.52%) | 97% |
| SciFact | 96/188 | 96/188 | 80% |
| QASPER | 30/250 | 41/250 | 50% |
| SciQ | 192/250 | 211/250 | 85% |
| Recall at 1 / 5 / 10 | 88.33% / 97.07% / 98.20% | same | 92% / 98.5% / 99.5% |

The exact match difference vs 925 was -9.13 percentage points for Standard (95% interval
-12.20 to -6.25) and -3.13 for Pro (-5.49 to -0.78). Refusal rose 5.40 and 0.53 points.
Pro's refusal interval includes zero. Intervals resample 35 article clusters 5,000 times.
Do not optimize thresholds on these results.

## Ten workstreams

1. **Answer selection.** Up to five reader spans per passage, individual margins,
   a literal generator proposal, a common ranker and a conflict check across passages.
   The new policy rejects too many correct answers. Inspect false refusals on a separate
   development set before considering replacement of the earlier policy.
2. **Strict Academic Mode 2.5.** Checks dates, units, named entities, study populations,
   negation, causal scope, significance and relationship direction. Reverse-relationship
   corrections require literal agreement, different book IDs and distinct source hashes.
   Both editions passed 1,000 templated rejections, 200 corrections and 200 conflicting
   evidence tests. This does not demonstrate 98% independent false-premise rejection.
   The paired single-passage test produced no Verified answers. Mocked agreement,
   duplicate-hash, ambiguity and contradiction checks cover the branch, not its precision.
3. **Science.** Relevance, direction, polarity and statistical evidence checks, with a
   separate scientific passage scorer. [Claims](claims926.csv) separate 188 annotated
   SciFact development cases from 312 historical controls, not 500 independent claims.
   The classifier used 109 other training cases. Correct development decisions rose
   from 81 to 96. Supplied-evidence QASPER and SciQ are reused extractive subsets.
   The scientific passage scorer was added after an initial Standard development run;
   these are not blind tests. [Standard](science926-std.csv) | [Pro](science926-pro.csv).
4. **Model shortlist.** Two readers by two generators, 736 historical prompts per
   combination before final entailment testing. Llama 3.2 1B vs Qwen3 8B: 212 vs 228
   correct of 368 answerable on Standard, 261 vs 266 on Pro. Median saved proposal
   times 0.040 vs 0.314 s. Standard retains Llama; Pro also includes Qwen. No broad
   embedding, reranker or energy sweep. [Standard](trials926-std.csv) | [Pro](trials926-pro.csv).
5. **PDF evidence.** Citation inspection includes digest, section, available captions,
   OCR geometry and confidence, unambiguous cell labels and candidate reasoning.
   Reindex old documents. Both editions found 199/200 automated locations in 100
   papers (2,751 pages). Both answered and located BLEU 28.4 and GLUE 80.5.
   [198 additional review slots](review925.json) are ungraded. The 95% answer and
   99% location goals on 200 reviewed questions are unmeasured.
6. **Retrieval.** Adaptive candidate depth, scientific aliases, deduplication, diverse
   documents for comparisons and length-grouped reranking. [Plain-text ranks](retrieval926.json)
   record 1,325 / 1,456 / 1,473 hits of 1,500; zero indicates a miss. This is not PDF QA.
7. **Calibration.** Historical 925 data grouped by article into 1,409 fit, 855
   calibration and 736 diagnostic cases. Separate candidate and answerability scores.
   The app shows historical reliability and current confidence counts, not estimated
   accuracy for the user's library. Frozen ECE uses ten bins on returned answers.
8. **Startup.** Staged restoration, deferred system voice enumeration and inline setup
   instead of a first-run modal. The initial Standard setup sheet needed fallback on
   all ten first-run paired tests. The revised test uses whitespace-only changes to
   exercise real saves; unmodified JSON intentionally does not get rewritten.
9. **Shutdown.** Native close routing, weak window reference and a guard against
   duplicate asynchronous termination replies. The last menu stress run missed the
   200/200 target. See lifecycle results below. No monitored orphan processes.
10. **Evidence gate.** [Standard controls](controls926-std.csv) and [Pro controls](controls926-pro.csv):
    299/300 and 300/300 numeric; 200/200 two-source selections each; both returned
    neutral for 302/312 mismatched proofs. Generated controls are not human questions
    or synthesis evaluations. The proposed independent 5,700-case evaluation is incomplete.
    Missing data blocks promotion.

## Lifecycle

[Final instrumented observations](lifecycle926.csv) on Apple M5 Pro, with concurrent
jobs and large wall-clock gaps. Onboarding was skipped for this menu matrix. No
runs were dropped. The first pre-inline candidate got 198/200 and 197/200; its
results do not replace the final run.

| Menu test | Standard | Research Pro | Target |
| --- | ---: | ---: | ---: |
| All conditions passed | 169/200 | 174/200 | 200/200 |
| First window observed | 199/200 | 198/200 | 200/200 |
| Observed median / p95 seconds | 0.278 / 0.367 | 0.281 / 0.354 | 0.8 / 2 |
| Command-W fallbacks | 30/50 | 24/50 | 0 |
| Saved both files, exit code 0 | 200/200 | 200/200 | 200/200 |
| Median shutdown without fallback | 0.474 s (170) | 0.483 s (176) | 1 s |
| Active work without fallback | 4/5 | 4/5 | 5/5 |

Observed percentiles exclude missing measurements. Incomplete runs fail the timing
gate. All menu fallback events were Command-W. Both active-work tests needed fallback
for narration; inference, export, OCR and indexing passed. A fallback sent SIGTERM;
an exit status of zero after fallback does not count as graceful.

Unmodified signed apps, each launched twice in ten disposable homes: 19/20 Standard
and 20/20 Pro. All 40 received external quit, persisted both files and exited without
fallback. Observed first/repeat medians were 0.274 s (9) / 0.264 s (10) and 0.271 s
(10) / 0.283 s (10). A separate two-launch test passed 2/2 Standard (first window
6.96 s) and 1/2 Pro (first window timed out, external quit not delivered).
These are not controlled cold-cache launches. Dock and active-work exits on
unmodified binaries remain unverified.

## Packaging

Both offline suites exited 0 with external traffic denied and loopback permitted.
5,871 / 5,880 offline resources checked; sampled process RSS 1.94 / 8.20 GiB, not
GPU memory. Local model checks, neural narration, export, citation exchange,
OCR, strict QA, five adversarial and four session recovery checks passed. The
final UI rebuild kept the exact offline resource manifests; the offline suite
uses a separate Swift test executable. Additional checks passed for ten Python
policy tests, table labels, journal recovery, child cleanup and 1,000-item restore.
The 90-second endurance run covered 61 pages and 2,423 searches.

Both final DMGs were mounted read-only with checksum verification. Each arm64
app passed strict signature verification. Its executable, Info.plist and
CodeResources matched the staged copy. All five evaluation hashes per image
passed. Final reports and hashes live outside the disk images.

| Image in .build | Bytes | SHA-256 |
| --- | ---: | --- |
| Ryzomatic-0.9.2.6-Standard-arm64-offline.dmg | 2645809940 | `23907b0f0238a7ecffa7903d1754ce19ebf68ddee2d8ad275b473f01b88c056f` |
| Ryzomatic-0.9.2.6-Research-Pro-arm64-offline.dmg | 7750142986 | `fe54a4984be1d21936ccf3e5542510f756d6fc1ac97e944fa415adec3bb7e89d` |
