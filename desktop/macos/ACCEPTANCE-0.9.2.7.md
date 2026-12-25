# Ryzomatic macOS 0.9.2.7 (20) acceptance

**Testing only. Promotion blocked.** Both offline arm64 images were built and
verified. Exact answers recovered above all four prior policies on the paired
regression set, but more unanswerable questions received an answer. Do not use
confidence or a citation alone to establish correctness. Back up the shared
library and run only one edition at a time.

## Acceptance matrix

| Test | Standard | Research Pro | Target | Result |
| --- | ---: | ---: | --- | --- |
| Answerable exact (1,500) | 71.33% | 78.67% | 75% / 85% | Fail |
| Correct / attempted on answerable | 1,070 / 1,210 | 1,180 / 1,308 | At least 939 / 1,052 and 1,109 / 1,222 | Pass |
| Unanswerable refusal (1,500) | 86.40% | 92.47% | 98% | Fail |
| Templated false premises | 1,500/1,500 | 1,500/1,500 | 98% | Controls only |
| Independent false premises | Not run | Not run | 98% | Blocked |
| Returned literal in evidence | 1,414/1,414 | 1,421/1,421 | 100% | Pass |
| SciFact (188) | 62.77% | 62.77% | 80% | Fail |
| QASPER (250) | 19.20% | 23.20% | 50% | Fail |
| SciQ (250) | 78.40% | 85.20% | 88% | Fail |
| Shared retrieval recall at 1 / 5 / 10 | 89.20 / 97.20 / 98.13% | Same rank list | 92 / 98.5 / 99.5% | Fail |
| Cached PDF location probes | 199/200 | 199/200 | 99% | Pass |
| Reference PDF answer and location | 2/2 | 2/2 | 2/2 | Pass |
| Human-reviewed answer + citation / location | No labels | No labels | 95% / 99% | Blocked |
| Returned-answer calibration error | 2.83% | 4.15% | At most 2% | Fail |
| Precision at confidence >= 0.90 | 171/177 (96.61%) | 772/825 (93.58%) | 97% | Fail |
| Sampled offline process RSS | 1.93 GiB | 8.16 GiB | At most 12 / 20 GiB | Pass |
| Signed first / repeat home median | 0.302 / 0.307 s | 0.311 / 0.297 s | 1.5 / 0.8 s | Proxy only |
| OS-cold median | Not measured | Not measured | 1.5 s | Blocked |
| Menu first-window p95 | 0.994 s | 0.989 s | At most 2 s | Instrumented pass |
| Menu shutdown median | 0.902 s | 0.888 s | At most 1 s | Instrumented pass |
| Clean menu cycles | 500/500 | 500/500 | 500 each, no orphan | Instrumented pass |
| Initial signed external quits | 2/2 | 1/2 | 2/2 | Pro failed |
| Signed paired / populated homes | 20/20 and 3/3 | 20/20 and 3/3 | No losses | Pass with warnings |
| Independent suite | Not run | Not run | 10,000 each | Blocked |

## Ten workstreams

1. **Exact answers.** Protect the extractive reader against conflicting generator guesses,
   check type and word boundaries and retain a decision audit. On the same 3,000
   SQuAD v2 development IDs, exact rose from 797 to 1,070 and 1,044 to 1,180.
   The paired gains vs 0.9.2.6 were 18.20 and 9.07 percentage points (95% article
   bootstrap intervals 15.53 to 21.12 and 7.42 to 10.77). This is policy replay
   with cached reader outputs and proposals, fresh verification and supplied
   evidence, not end-to-end library accuracy. Articles can overlap development.
2. **Strict Academic Mode 2.6.** Check premises before extraction, recheck suspected
   contradictions in context, withhold close competing answers and require different
   documents and fingerprints for Verified or Corrected. Different documents can
   repeat a common source. Refusals fell from 1,421 to 1,296 and 1,425 to 1,387.
   Both policies passed five sets of 300 generated premise controls, 750 corrections,
   750 conflict controls, 750 two-source controls and 750 quantity/statistic controls.
   Only 272/312 mismatched proofs were treated as neutral. These are not blind tests.
3. **Scientific evidence.** Added multi-sentence and numeric checks, direction,
   population, significance and causation checks. SciFact uses only the 188
   development claims with labeled evidence (118 correct). QASPER and SciQ use
   supplied evidence and literal answers, not the published leaderboard protocols.
   Supplementary diagnostics, Standard / Pro: answerable 712/765 of 1,000,
   unanswerable 441/467 of 500, QASPER 7/8 of 50 and SciQ 363/378 of 450.
4. **Model comparison (partial).** Compared two readers with three generators on
   the same 1,168 development prompts per pairing (562 answerable, 606 missing).
   Correct counts for Llama 3.2 1B, Qwen3 8B, Qwen3 14B were 404/404/406 with
   RoBERTa and 446/451/451 with DeBERTa. Generator median times were 0.039,
   0.292 and 0.470 s, measured separately, not end-to-end. No 14B improvement
   on Pro. Retain Standard 1B and Pro 1B + 8B. Other sizes, Gemma, alternate
   embedding models and comparative energy use were not evaluated. The 14B
   model was for evaluation only. RSS is sampled process memory, not GPU usage.
5. **PDF citations.** Rebuild cached page geometry for column bands, wide elements,
   captions and footnotes; narrow highlights to literal evidence and check stale
   origins. On 100 papers (2,751 pages) initial indexing located 200/200 samples,
   cached runs 199/200 each. Both found the two reference answers and locations.
   The probes check PDFKit ranges and nonempty geometry, not human correctness.
6. **Hybrid retrieval.** Added lexical and rare-term weighting, expanded queries
   and a fallback for insufficient evidence. On 1,500 answerable queries, hits
   changed from 1,325/1,456/1,473 to 1,338/1,458/1,472. Top ten lost one hit.
7. **Calibration.** General, numerical and scientific profiles use historical or
   training examples. The general and numeric splits are grouped by article.
   Numeric calibration is small (33 and 30 examples). See [reliability](reliability927.html)
   for ten equal-width bins on returned answers; scores are not calibrated
   probabilities for a new library.
8. **Startup.** Library lease and recovery work moves off the main thread. The
   first signed Standard launch took 8.32 s; Pro missed the 20 s window limit,
   needed fallback termination and did not save. The next Pro launch took 6.91 s.
   Later ten paired homes per edition passed; these do not purge OS caches.
   Both editions restored all IDs and notes across three 1,000-document runs.
   All six logged an NSTableView reentrant delegate warning. Investigate before
   promotion. A separate 90 s stress run completed 2,494 searches over 61 pages.
9. **Shutdown.** Unified File Close, reader close and termination. The final
   instrumented series dispatched 125 of each route (Command-Q, Command-W, close
   button and termination) per edition; both files saved with exit 0, no fallback
   or detected leftovers. Earlier pilots exposed a close binding failure and a
   Pro timeout. The 500-cycle builds used updated lifecycle code with previous
   resource trees, not the unmodified distribution. Separate final instrumented
   builds passed five work probes each: inference, narration, export, OCR and
   indexing. Only the first three reported a live worker process. Work probes
   alone allow 90 s for launch (Pro first window 27.07 s). Physical Dock,
   sleep/wake and signed in-flight workload checks remain unverified.
10. **Independent evaluation (incomplete).** Implemented intake, overlap checks,
    immutable input fingerprint and a runner for 9,500 reviewed text cases
    plus 500 reviewed PDF questions. Prepared five review slots per paper;
    zero were human-graded. No independent text set was provided. Do not combine
    replay, training, templates or repeated probes to claim 10,000 independent tests.

## Image verification

Both offline resource tests passed with outbound connections blocked except
loopback and local sockets: 5,868 / 5,876 resources, adversarial 5/5, session
recovery 4/4 and two traceable model answers per bundled generator. No detected
leftover app processes. The 18 Python unit tests across 925, 926 and 927 passed.
Swift acceptance and recovery checks passed. The overall release check exits 1.

Both images passed read-only mount verification, strict arm64 signature checks
and all seven listed evaluation file checksums. Executable, Info.plist and signed
resource manifest matched the respective staged copy. Local ad-hoc signatures
only, not Developer ID notarization. See [reproduction](TESTING-927.md).

| File under .build | Bytes | SHA-256 |
| --- | ---: | --- |
| Ryzomatic-0.9.2.7-Standard-arm64-offline.dmg | 2646103648 | `f31354716a5196ef3e9b5eb65da45e152ffe75dab4b9ded59a8a1e1eb3daad73` |
| Ryzomatic-0.9.2.7-Research-Pro-arm64-offline.dmg | 7750280006 | `2c803d907937ec99b139685891725c1d52b909ecb99ba8852b6c347c807915ff` |
