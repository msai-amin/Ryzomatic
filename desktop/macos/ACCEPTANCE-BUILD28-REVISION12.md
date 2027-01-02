# Apple-first build 28: revision 12

**Test candidate only. Release blocked.** Apple retrieved annotated evidence
for 28/32 answerable questions on 38 new papers, returned a quote on 10/32,
cited an annotated paragraph on 3/32 and issued 0/32 verified verdicts.
The unanswerable subset had one unsupported quote in six cases. With no
explicit predictions, polarity precision is undefined, not 100%. P1 unchanged.

## Evidence handling

The Pro reader now considers eligible supplemental statements for unanswered
questions. It ranks supporting spans by evidence strength, keeps an existing
answer and source, and refuses to label disagreements. A recognized introduction
of a single named subject followed by an immediate pronoun reference can be
evaluated together. The input to inference resolves that reference, while
the actual citation must uniquely match the original contiguous text in one
passage. This does not support arbitrary cross-paragraph inference.

Calibration used six synthetic triples (affirmative, negative and neutral).
Five positive examples had entailment 0.968-0.978; one paraphrase scored
0.421. Negative examples scored 0.734-0.799 for contradiction. Neutral
examples reached 0.976 for entailment and 0.713 for contradiction. The
decision gates require 0.90 support with at most 0.10 contradiction, or
0.70 contradiction with at most 0.30 support and explicit local negation.
Subject, predicate and preflight checks still apply. This is threshold
selection on small controls, not validated probability calibration.

## Full-text validation

New Apple-only QASPER samples use training and development article text,
excluding earlier document IDs, normalized titles and questions. Candidate
inputs and labels were separately hashed before inference. Labels are
existing dataset annotations, potentially single-annotator, not independent
human adjudication of these predictions. Text retrieval tests do not measure
PDF layout, OCR or the original PDF page location. The harness considers
up to 1,200 characters per candidate paragraph.

| Apple sample | Annotated passage retrieved | Quote returned | Annotated citation | Explicit verdict | Unsupported quote |
| --- | ---: | ---: | ---: | ---: | ---: |
| 22 papers, paired with 11c | 15/16 | 4/16 | 2/16 | 0/16 | 1/6 |
| 16 further answerable papers, 12 only | 13/16 | 6/16 | 1/16 | 0/16 | n/a |

Both sets contained eight yes and eight no references. The paired result was
unchanged from 11c, including the unsupported quote on 1908.07195. The
second set was reserved after the review ordering adjustment, with no change
to inference thresholds. The additional review option is not a verified answer.

## Selection audit

Against the same screened supplemental pools, replacing the top three
with a cross-encoder rerank changed annotated paragraph hits from 2 to 3,
5 to 3 and 4 to 3 on the three earlier samples, and 6 to 6 on the paired
holdout. That ordering was rejected. The final rule preserves the first three
and suggests up to one distinct ranked passage. On the same pools this gives
3, 5, 4 and 7 hits respectively. This is a pool audit, not a claim about
which passages people read. The original holdout run preceded the review-only
adjustment. The final review rule was replayed against the same candidates.

## Regression and tests

Across Apple, verifier only, Llama and Qwen, 35 polar items per path were
rerun from the 294-question earlier suite. The 259 unchanged rows were reused.
All 36 QASPER comparisons retained exact answers, positive coverage and exact
citations with no new unsupported accepts. Abstract controls stayed at 18/18
exact and 0/18 false accepts. Prior holdout provider and unsupported-answer
failures remain. Apple also reran the 64 older polar papers without losing
prior quotes or citations. The stricter validation gate remains red.

Verifier and Apple controls passed 16 attribution tests, 13 semantic, 12
premise, 17 boundary, 12 answer-type and 14 numerical checks, paired source
and refusal tests, plus supplemental linked evidence and conflict handling.
Native build and Writer/test.sh passed, including offline WebKit and PDF tests.

## Reproduction

From desktop/macos with the archived fixtures and pinned local assets:

- Run `PAPER_SET=transfer node Writer/polar-evidence.mjs` to prepare inputs.
  Use sensitivity for the second sample. Baseline requires revision 11c
  application sources with the transfer fixture loader.
- On clean result paths use `PAPER_SET=transfer PAPER_RUN=revision12 bash Writer/compare.sh papers apple`
  and repeat with sensitivity and polar-development. Use evidence-regression
  with verifier, llama, qwen and apple for the earlier suites.
- Score with `PAPER_SET=transfer node Writer/polar-evidence.mjs revision11c-apple revision12-apple`
  or `PAPER_SET=sensitivity node Writer/polar-evidence.mjs revision12-apple`.
  Both exit nonzero as expected. Use the papers.mjs and cross-domain.mjs
  scorers for prior regression sets.
- Run `POLAR_CALIBRATION=1 bash Writer/compare.sh verifier` to inspect the
  polarity controls. For review order use `PAPER_SET=review-rank bash Writer/compare.sh papers verifier`
  and `PAPER_SET=transfer node Writer/polar-evidence.mjs --rank`.

Next: instrument the rejection reasons per candidate window and separately
measure failures to parse the question, bind the subject, locate the source
and verify the predicate. Keep the current thresholds until evidence shows
which failure dominates.
