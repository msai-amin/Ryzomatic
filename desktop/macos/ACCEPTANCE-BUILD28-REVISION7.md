# Apple-first build 28: revision 7

**Research Pro test candidate only.** Compared with [revision 6](ACCEPTANCE-BUILD28-REVISION6.md),
both shared false accepts are resolved without losing a previously exact answer,
its citation or positive coverage. Apple provider availability and exact accuracy
remain open. P1 is separate and unchanged.

## Claim verification

Strict comparison questions now need a comparative outcome for the requested
baseline, not just a mention of benchmarking (2001.03131). Automation claims
need evidence linking the action and object locally, with polarity checked by
the bundled scientific verifier. Different hyperparameters alone do not imply
automatic optimization (1611.04798). These checks cover specific question forms,
not unrestricted semantic inference. No benchmark IDs or labels enter the checks.

## Regression results

All four paths use the Pro verifier. The 20-paper set was rerun in full.
For the earlier 150 questions, the two matching the changed claim routes
were rerun per path and 148 unaffected results carried forward from revision
6 (6b for original). The 170-question totals below are not a full live rerun.
Retrieval pools, prior exact citations and positive coverage were retained.

| Path | 20 papers: exact /16 | False accepts /4, before to after | All prior exact /96 | Answered /96 | False accepts /74 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Apple | 5 | 2 to 0 | 56 | 73 | 0 |
| Verifier only | 4 | 2 to 0 | 52 | 66 | 0 |
| Llama | 4 | 2 to 0 | 52 | 67 | 0 |
| Qwen | 6 | 2 to 0 | 55 | 71 | 0 |

The holdout scorer still exits nonzero: Apple's prior provider block on
2002.08902 was carried forward, not retested or counted as a correct refusal.
Strict results are not raw draft scores.

## New cross-domain check

18 distinct 2025 [OpenAlex](https://openalex.org/) abstracts, six per field,
title-disjoint from the prior sets. [DOIs and test cases](Writer/cross-domain.json).
Each had one supported question and one unsupported by the abstract, not
necessarily the full paper. Questions and gold spans were authored for this
test, not independently adjudicated. Input and label hashes were fixed before
inference. Both revisions ran all 36 questions on every path, without gold
labels in model inputs. All four paths had identical aggregate results.

| Field | Exact | Answered | False accepts, before to after |
| --- | ---: | ---: | ---: |
| Physics and astronomy | 5/6 | 6/6 | 1 to 0 |
| Earth and planetary sciences | 4/6 | 6/6 | 0 to 0 |
| Economics, econometrics and finance | 4/6 | 6/6 | 0 to 0 |

No unanchored answers, provider blocks or execution errors on this set.
The additional correction concerned automatic distance optimization
([source](https://doi.org/10.1093/rasti/rzaf038)). No exact gains: Apple
returned four shortened phrases and one extra acronym (DOLS). No rescoring.
This small paired sample does not establish full-text or population accuracy.

## Reproduction

From desktop/macos with the prior evaluation fixtures and packaged models:

- Run `node Writer/cross-domain.mjs --prepare` to check the pinned inputs.
  Only a missing abstract cache requires OpenAlex access; changed text fails closed.
- For a clean results directory with baseline files, use
  `PAPER_RUN=revision7 PAPER_SET=cross bash Writer/compare.sh papers verifier apple llama qwen`
  and repeat with `unseen`. First-run outputs are protected. Use `CLAIM_DELTA=1`
  for original, holdout, blind and fresh to reproduce incremental results.
- Score with `node Writer/cross-domain.mjs revision7-verifier revision7-apple revision7-llama revision7-qwen`
  or set PAPER_SET and use Writer/papers.mjs with those same arguments.
- Writer/compare.sh verifier and apple-strict passed 13 claim contrasts, 14
  numerical checks, context and decline safeguards, 8/8 sourced positives and
  8/8 abstentions each. Writer/test.sh passed, including offline WebKit, PDF
  menus and 300-page editing. Native build and offline Research Pro candidate
  packaging passed with unchanged pinned verifier assets. No DMGs rebuilt.
