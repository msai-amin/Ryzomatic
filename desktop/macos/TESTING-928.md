# 0.9.2.8 development: answerability and Strict Academic Mode 2.7

**M1/M2 preview only. Not a release.** Strict mode remains optional and its
default verifier is 2.6. The 2.7 selector is in Settings > Strict Academic Mode
> Verification in a newly built offline app. Existing DMGs are unchanged.

## Semantic premise verification: M3 on hold

Against `9e4313e`, Pro refused 8 of the 38 prior false accepts where the
generator and both readers agreed. **30 of 38 remain**. These eight account
for the entire Pro gain. Both editions preserved every previously exact
answer, every attempt on answerable questions and every correct refusal.

| Paired regression | Standard: prior to current | Pro: prior to current | Gate |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,115 to 1,115 (74.33%) | 1,186 to 1,186 (79.07%) | 75% / 85%: fail |
| Attempted / 1,500 | 1,270 to 1,270 (84.67%) | 1,312 to 1,312 (87.47%) | No loss: pass |
| Refused / 1,500 unanswerable | 1,413 to 1,419 (94.60%) | 1,397 to 1,405 (93.67%) | 98%: fail |
| False accepts | 87 to 81 | 103 to 95 | At most 30: fail |
| Returned answers found in source | 1,351/1,351 | 1,407/1,407 | 100%: pass |

In [Pro results](results928d-pro.csv), filter `prior_agreement=1` to audit
the pinned group. The scorer recomputes membership from the previous false
accepts, a positive Standard margin and normalized agreement of the Pro
extraction, Standard extraction and generator proposal. It verifies a digest
of the 38 ordered IDs. The app does not load the other reader for this check
or see group membership, labels or IDs. [Standard results](results928d-std.csv)
use the same questions. No model weights or score thresholds changed.

The [semantic checks](semantic928.py) compare the requested relationship and
scope with those attached to the literal span. A mismatch means insufficient
evidence, not proof of the opposite. It cannot serve as a second supporting
source. The eight new Pro refusals cover origin versus workplace, subject
versus creator, access holder versus resource, establishment versus writing,
start versus end of an interval, combined versus single-period counts,
comparative versus maximum, and qualified versus categorical negation.
Live worker tests vary the relationship while holding the proposed answer
fixed. These are bounded English rules, not general semantic understanding.

The separate frozen 925 development run retained 1,187 exact and 1,338
attempted, and improved correct refusals from 1,413 to 1,414. The grouped
out-of-fold check recorded 1,187 / 1,338 / 1,413. The [article bootstrap](intervals928d.csv)
estimates a +0.533 percentage point Pro refusal change (95% interval +0.240
to +0.865) and +0.400 Standard (+0.135 to +0.690). These describe a reused
regression set. The targeted errors informed rule design, so this is not
an independent evaluation. Some answers labeled unanswerable appear directly
supported by the supplied text. No labels were altered or excluded.

**Do not advance to M3.** Both editions miss the absolute M1 targets.
The 2,000 synthetic pairs per edition passed but do not certify M2; the
independently reviewed false-premise study remains unavailable.

## Answer fragments and qualifiers (9e4313e)

This iteration compares to `42e1b19`, the first dedicated Pro verifier.
The regression set is reused for diagnosis, not a blind evaluation. The
answerability weights and cutoff are unchanged. No question IDs, expected
answers or benchmark labels are inputs to the runtime checks.

| Paired regression | Standard: prior to current | Pro: prior to current | Acceptance |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,115 to 1,115 (74.33%) | 1,185 to 1,186 (79.07%) | 75% / 85%: fail |
| Attempted / 1,500 | 1,270 to 1,270 (84.67%) | 1,311 to 1,312 (87.47%) | No loss: pass |
| Refused / 1,500 unanswerable | 1,409 to 1,413 (94.20%) | 1,394 to 1,397 (93.13%) | 98%: fail |
| False accepts | 91 to 87 | 106 to 103 | At most 30: fail |
| Returned answers found in source | 1,357/1,357 | 1,415/1,415 | 100%: pass |

[Standard](results928c-std.csv) and [Pro](results928c-pro.csv) retained
every prior exact match, attempt on an answerable question and correct
refusal. These are now per-question checks as well as aggregate floors.
Pro added one exact answer. All three avoided Pro false accepts were
fragments of yes/no answers. The [article bootstrap](intervals928c.csv)
gives a 95% interval of 0.00 to +0.60 percentage points for the Pro
refusal change; the observed improvement may not transfer to new articles.

On 38 of the remaining 103 errors, the frozen generator proposal, Pro
extraction and a positive-margin Standard extraction agreed after benchmark
normalization. Agreement alone cannot rule out an unsupported premise.
The Standard reader comparison is diagnostic only, not a Pro dependency.

**M3 remains blocked.** Neither edition meets the M1 absolute thresholds.
Both editions passed the 2,000 paired synthetic premise controls, but there
is no independently reviewed false-premise corpus for M2 certification.

### Decision changes

M1 now checks whether the extracted text responds to an English do/does/did
question. An isolated entity or an echo of the question is not an answer.
Explicit negatives and alternatives are handled separately. Pro flags weak
relevance and missing confirmation in its audit. The flag is advisory.

M2 compares opposing qualifiers attached to the same term in the answer
sentence, checks for denials of a requested action and handles additional
regional adjectives and ordinal forms in Pro. These are limited lexical
checks, not a parser or general proof of the premise.

Two variants were rejected. The first combined a weak-score veto with
overly broad premise checks. It cut Pro false accepts to 101 but reduced
exact answers to 1,183 and attempts to 1,304. A second read of the answer
sentence and nearby evidence restored the aggregate floors after premise
fixes, but that veto still lost one correct answer and prevented no extra
false accepts. The final policy does not perform that extra inference.

On the separate 925 development IDs, the frozen Pro configuration recorded
1,187 exact, 1,338 attempts and 1,413 refusals versus 1,183, 1,334 and
1,413 respectively. The five-fold check for the new classifier gave
1,187 / 1,338 / 1,412. These are development results, not acceptance scores.

## First dedicated Pro verifier (42e1b19)

The new check passes the aggregate non-regression floors against the first
2.7 preview (`144a975`), but **neither edition passes M1**. The paired
replay uses the same 1,500 answerable and 1,500 unanswerable questions per
edition. Coverage counts attempts on answerable questions only.

| Measure | Standard, prior to current | Pro, prior to current | Gate |
| --- | ---: | ---: | --- |
| Answerable exact | 1,113 to 1,115 (74.33%) | 1,183 to 1,185 (79.00%) | 75% / 85%: fail |
| Answerable attempted | 1,268 to 1,270 (84.67%) | 1,310 to 1,311 (87.40%) | No net loss: pass |
| Correct refusals | 1,409 to 1,409 (93.93%) | 1,388 to 1,394 (92.93%) | 98%: fail |
| False answers on unanswerable | 91 to 91 | 112 to 106 | At most 30: fail |
| Literal trace among answers | 1,361/1,361 | 1,417/1,417 | 100%: pass |

Pro gained seven exact answers but lost five. Ten answerable questions
became attempts and nine became refusals. Six false accepts became refusals
and none changed the other way. Standard added two correct attempts and
changed no other answer/refusal decisions. These are **net** improvements,
not preservation of every previously correct answer.

The [paired intervals](intervals928b.csv) use 5,000 bootstrap resamples of
35 articles. Pro refusal improved by 0.40 percentage points (95% interval
+0.074 to +0.763); exact changed by +0.13 points (-0.292 to +0.614).
This cannot rule out an exact regression on new data. These are descriptive
intervals on a reused regression set, not a blind evaluation. The classifier
and cutoff were fixed before replay, but premise rules and fallback behavior
were revised after diagnostic runs. The unguarded candidate was rejected for
losing exact answers and coverage. No regression labels are used to fit weights.

**M2 is not certified.** Both editions rejected 2,000 generated negative
controls and passed the corresponding positives through the premise screen.
These are ten patterns across 200 years with a mocked reader, not 2,000
independently reviewed false premises, nor a test of positive answer accuracy.
The independent review set is unavailable. Do not count the SQuAD refusals
or these controls as an independent false-premise pass.

### What changed

The dedicated Pro verifier checks sentence relevance both with the literal
span and with that span masked. It combines the difference, direct relevance,
reader signals and two entailment/contradiction pairs. It loads the existing
offline ranker on demand. It cannot supply an alternative answer. A below-cutoff
candidate can survive only if the prior classifier passes and either the literal
proposal agrees or the ranker logit exceeds 2.5. This fallback cannot override
premise or contradiction checks. The audit records the reason for retention.

The feature set and 0.57 cutoff were selected on five article-grouped folds
of the 3,000 historical 925 examples. The development constraints require
at least eight extra exact answers, eight extra attempts and an improvement
in refusal over [the original development decisions](prior928-pro.csv).
The profile records selection-time counts. With the final premise screen,
the guarded development results are 1,183 exact, 1,334 attempts and 1,412
correct refusals versus 1,163, 1,311 and 1,408. Only the new classifier's
predictions are out of fold; the previous classifier already saw these IDs.

M2 adds passive and negated relationships, dated clauses, and checks for
unsupported causes. Pro also compares numbered subjects, alternative date
and numeric forms and spelling variants. These comparisons never rewrite
the quoted source. Regional adjective matching remains heuristic.

## First preview (144a975)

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

### Original classifier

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
passages, model files and raw development outputs under .build. For comparison,
use the committed profiles without refitting.

1. Create .build/928/std and .build/928/pro. Link each folder's Piper to its
   corresponding offline runtime. Stage the Pro Ranker with `bash ranker.sh
   .build/928/pro .build/928/pro/Piper/runtime/bin/python` or link its Ranker
   directory to the existing .build/ranker92 assets.
   Run `bash verifiers.sh .build/928/std Standard`
   and `bash verifiers.sh .build/928/pro Research-Pro`. Both check pinned
   weights and test the older and new protocol.
2. Run test925.py, test926.py, test927.py and `PY -IB test928.py --offline`.
   All 45 tests passed. Additional controls: 1,500 generated premise refusals,
   750 two-source corrections and 750 conflicting-date refusals. The controls
   exercise decision logic, not independent adversarial accuracy.
3. Compile the Smoke.swift and Acceptance.swift suite as in TESTING-927.md.
   Place separate copies beside Offline links to the two staged 928 directories.
   Run each with `--strict928 -strictAcademic YES -strictAcademic27 YES`.
   Both native checks passed: literal answer in both versions, rejected premise,
   review evidence with no supporting citations, persistence and document removal.
   The native runner was reused; this revision has no Swift changes.
4. Run `PY -IB score928.py std` and `PY -IB score928.py pro` to regenerate the
   results928d CSVs. Both reuse fixed local proposals and reader outputs and
   run live NLI; Pro also runs the ranker. Add `--check` to inspect the
   committed CSVs without inference. Exit 1 is expected until all numeric
   goals pass. Run `PY -IB intervals927.py --928d` to regenerate intervals.
5. To check development separately, run `PY -IB trainpro928.py --cache`
   once with the historical models and inputs, then `PY -IB trainpro928.py
   --check`. This checks weights and guarded performance with the frozen
   cutoff. Running without flags selects a new candidate under .build/928
   without replacing the installed profile.

No independent false-premise study, full packaged application lifecycle,
scientific evaluation, or release certification was performed in this phase.
