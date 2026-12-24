# 0.9.2.8 development: answerability and Strict Academic Mode 2.7

**M1/M2 preview only. Not a release.** Strict mode remains optional and its
default verifier is 2.6. The 2.7 selector is in Settings > Strict Academic Mode
> Verification in a newly built offline app. Existing DMGs are unchanged.

## Historical replay

The same 1,500 answerable and 1,500 unanswerable SQuAD v2 development IDs
were used per edition. These are paired regression results, not independent
acceptance or end-to-end library search results.

| Measure | Standard 2.6 | Standard 2.7 | Pro 2.6 | Pro 2.7 |
| --- | ---: | ---: | ---: | ---: |
| Answerable exact | 1,070 (71.33%) | 1,113 (74.20%) | 1,180 (78.67%) | 1,183 (78.87%) |
| Answerable attempted | 1,210 | 1,268 | 1,308 | 1,310 |
| Correct refusals | 1,296 (86.40%) | 1,409 (93.93%) | 1,387 (92.47%) | 1,388 (92.53%) |
| False answers on unanswerable | 204 | 91 | 113 | 112 |
| Literal trace among returned answers | 100% | 100% | 100% | 100% |

Both editions passed the exact and coverage floors. Neither reached the 75% /
85% exact or 98% refusal goals. Standard gained 94 exact answers and lost 51;
144 incorrect answers became refusals, but 31 former refusals became errors.
Pro gained 18 exact answers and lost 15; 8 incorrect answers became refusals
and 7 former refusals became errors. A net gain of one refusal in Pro is not
evidence of a reliable improvement. Both remain below the 0.9.2.6 refusal counts
(1,421 and 1,425). Do not promote on these results.

## Implementation

M1 preserves the 2.6 literal span extractor. A separate logistic classifier
uses the reader's no-answer margin, proposal and agreement indicators and two
contradiction signals. Even a high reader margin must pass this check. The
Standard build also includes the quantized DeBERTa reader as a lazy secondary
check (about 521 MiB on disk). It can inform eligibility but cannot substitute
its answer. Pro already uses DeBERTa and does not add a second model.

Training used the historical 925 questions with double weighting for prior
false accepts. Five article-grouped folds were used to choose thresholds on
out-of-fold predictions from the basic screen. The objective was correct
answers minus false accepts, requiring at least eight extra exact answers and
eight extra answerable attempts over the development baseline. Thresholds
were fixed at 0.67 / 0.50 before the paired replay. The answerability score is
not a calibrated guarantee. No 926 regression IDs were used for fitting, but
articles can overlap. The extended premise checks were revised after diagnostic
runs, so the replay is not a blind test.

M2 checks event direction, dates, comparisons, unsupported causation and
conflicting passages. Verified and Corrected need matching literal evidence
in two documents with distinct fingerprints. Ambiguous and Contradicted
findings can expose review passages separately from supporting sources.
Insufficient evidence and competing claims do not produce an accepted answer.
These are bounded English-language checks, not a general logic engine.

## Local reproduction

Work from desktop/macos using the historical files in [TESTING-927.md](TESTING-927.md).
Use the bundled Piper/runtime/bin/python with -IB (PY below). Keep source
passages, model files and raw development outputs under .build. To retrain
in a separate worktree run `PY -IB fit928.py std --cache` then
`PY -IB fit928.py std` and repeat for pro. For comparison, use the committed
profiles without refitting.

1. Create .build/928/std and .build/928/pro. Link each folder's Piper to its
   corresponding offline runtime. Run `bash verifiers.sh .build/928/std Standard`
   and `bash verifiers.sh .build/928/pro Research-Pro`. Both check pinned
   weights and test the older and new protocol.
2. Run test925.py, test926.py, test927.py and `PY -IB test928.py --offline`.
   All 29 tests passed. Included controls: 1,500 generated premise refusals,
   750 two-source corrections and 750 conflicting-date refusals. The controls
   exercise decision logic, not independent adversarial accuracy.
3. Compile the Smoke.swift and Acceptance.swift suite as in TESTING-927.md.
   Place separate copies beside Offline links to the two staged 928 directories.
   Run each with `--strict928 -strictAcademic YES -strictAcademic27 YES`.
   Both native checks passed: literal answer in both versions, rejected premise,
   review evidence with no supporting citations, persistence and document removal.
   The full Swift app also passed type checking.
4. Run `PY -IB score928.py std` and `PY -IB score928.py pro` to regenerate the
   paired CSVs. Each reuses fixed local proposals and reader outputs, running
   the NLI verifier on the supplied passage. Add --check to inspect the committed
   CSVs without inference. Exit 1 is expected until all numeric goals pass.

No independent false-premise study, full packaged application lifecycle,
scientific evaluation, or release certification was performed in this phase.
