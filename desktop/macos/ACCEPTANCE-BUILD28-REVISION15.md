# Apple-first build 28: revision 15

**Test candidate only. Release blocked.** More clause constructions pass
controlled tests. There is no measured gain in verified answers on real
papers. P1 is unchanged.

## What changed

- Bind the subject to its first action, then check both the instrument
  and the purpose. Support fronted purpose clauses, explicit "using"
  constructions, selected gerunds and coordinated actions with a shared
  subject. Do not infer completion from a purpose or infer non-use from
  failure to complete the action.
- Check the embedded subject in affirmative findings, not speculation
  or negation of the reporting verb. Recognize a trailing result clause
  and keep decimal measurements within the same evidence window.
- Role checks do not replace scientific inference. The entire sentence
  remains available for scoring and literal citation. Existing preflight,
  conflict, negation, quantifier, comparator and citation requirements
  still apply. Yes: entailment >= 0.90 and contradiction <= 0.10. No:
  local negation, contradiction >= 0.70 and entailment <= 0.30.

## Apple paper results

A verified answer must have explicit correct polarity and a citation to
an annotated paragraph. Quotes alone do not count. Each row below counts
answerable questions only, not passages.

| Set | Reference retrieved | Quoted | Reference cited | Verified |
| --- | ---: | ---: | ---: | ---: |
| Previous 112, revision 14 | 87 | 36 | 8 | 3 |
| Previous 112, revision 15 | 87 | 36 | 8 | 3 |
| Fresh balanced 16, revision 14 | 10 | 3 | 1 | 0 |
| Fresh balanced 16, revision 15 | 10 | 3 | 1 | 0 |
| Separate syntax diagnostic 8, revision 15 only | 7 | 3 | 1 | 0 |

All seven previous cohorts reran in full. The 22 prior unsupported questions
retained four unsupported quotes and no explicit verdict. All earlier
verified answers were affirmative. No new unsupported accepts, lost quotes,
changed citations or lost verified verdicts. Ordered retrieval pools were
identical across the 150 paired rows, including the 16 fresh papers.

On the earlier polar cohort, a result clause containing decimals now reached
0.981 entailment for a completed manual evaluation (paragraph index 5).
The original quote about deciding to run an evaluation was from paragraph
36. The verifier correctly kept the original text and withheld the verdict
instead of assigning it evidence from another paragraph. Not a recovery.

## Fresh validation

QASPER article text, excluding all previously used document IDs, normalized
titles and questions. Input and annotation hashes were pinned before each
run. The balanced set (8 yes, 8 no) used the revision 14 baseline before
changing the verifier. After the paired test, a separate syntax filter on
questions selected 8 additional papers (6 yes, 2 no); this was an unpaired
diagnostic, not a second blind comparison. Neither set was used for tuning.
Existing annotations, including singleton labels, are not a new human
review. No fresh unanswerable items or PDF layout tests in these cohorts.

| Furthest stage of an annotated passage | Balanced | Diagnostic |
| --- | ---: | ---: |
| Not retrieved | 6 | 1 |
| Question parsing | 1 | 1 |
| Preflight | 1 | 0 |
| Attribution | 8 | 6 |

Among rejected windows in annotated passages, 47 lacked required terms, 33
failed argument binding, and 6 failed scope checks. No such window reached
the final confidence threshold. Next evaluate evidence retrieval with
predicate paraphrases and nominal complements, keeping exact entity and
scope constraints. Use new papers for future blind tests.

## Regression gates

- Apple and verifier-only: 91/91 attribution controls (40 new), including
  exact sentence preservation, 12 premise and 13 semantic controls, 8/8
  exact sourced answers and 8/8 abstentions on paired controls.
- 294-question regression suite: 35 affected rows reran per engine; 259
  unaffected rows per engine reused. Across Apple, verifier, Llama and
  Qwen there were no lost exact answers or coverage, changed citations,
  or new false accepts. The cross-domain subset kept 18/18 exact answers
  and 18/18 refusals per engine.
- Nonzero gates remain: one Apple provider decline on holdout, one focused
  and three premise false accepts per engine, one full and one reserved
  false accept on Qwen, plus the academic yes/no failures above.
- Native build, Writer/test.sh and staged offline WebKit checks passed.
  The ad-hoc signed Research Pro candidate in .build/Apple-first/Revision-15
  passed strict signature verification with unchanged pinned verifier models.
  No DMG or release was published.

## Reproduction

Use desktop/macos, the archived samples and matching source revisions.
Do not overwrite first runs; PAPER_RUN does not switch verifier code.

- Prepare with `PAPER_SET=clauses node Writer/polar-evidence.mjs` and
  repeat with complements. The revision 14 clauses baseline uses the new
  sample loader and otherwise unchanged verification code.
- On clean output paths run `PAPER_SET=clauses PAPER_RUN=revision15 bash Writer/compare.sh papers apple`.
  Repeat with polar-development, clauses-development and complements.
- Score with `PAPER_SET=clauses node Writer/polar-evidence.mjs revision14-apple revision15-apple`.
  Repeat with polar, independent, confirm, transfer, sensitivity, trace and
  alignment. Use only revision15-apple for complements.
- Run `PAPER_SET=evidence-regression PAPER_RUN=revision15 bash Writer/compare.sh papers verifier llama qwen apple`
  and the papers.mjs and cross-domain.mjs scorers on the four paths.
