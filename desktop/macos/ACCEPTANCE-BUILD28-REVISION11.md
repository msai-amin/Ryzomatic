# Apple-first build 28: revision 11

**Test only. Release blocked.** Revision 11c improves candidate retrieval,
not verified answer yield. It retains the revision 10 reader's literal
citation. The first replacement-reader experiment is not the shipping path.
No P1 changes.

## Behavior

Strict Pro polar questions search for subject and predicate terms within
the selected documents and pages. Up to seven additional passages are
screened alongside primary evidence. The reader still chooses its quote from
primary evidence. Additional passages are for review or disagreement checks,
not automatic answer substitution. Verified yes/no text is separate from
the literal span. It requires a unique local statement in the same cited
passage containing that span, a recognized declarative claim, subject checks
and scientific inference support. Negative conclusions need explicit negative
evidence. Unsupported forms remain unlabeled; conflicting evidence cannot
authorize a label. The model and lexical checks are fallible.

## Apple results

Counts below compare revision 10 to 11c. A retrieved paragraph is in the
candidate pool, not necessarily shown or cited. A quote is not a verified
yes/no answer. An annotated citation means matching at least one human-labeled
body paragraph, not necessarily proving its label.

| Set | Annotated passage retrieved /16 | Answerable questions with quotes /16 | Annotated citation /16 | Unsupported quotes /8 |
| --- | --- | --- | --- | --- |
| Earlier polar development | 6 to 10 | 5 to 5 | 0 to 0 | n/a |
| First independent set, subsequently reviewed | 7 to 12 | 4 to 4 | 1 to 1 | 3 to 3 |
| Untouched confirmation set | 6 to 12 | 4 to 4 | 0 to 0 | 0 to 0 |

**Zero explicit verdicts** on these three Apple sets under 11c. No polarity
accuracy estimate is justified. The first experimental replacement (11)
lost coverage on the first independent set (4 to 1), lost the reference
citation and incorrectly answered yes for evaluation on *other* datasets
and for *any language*. Its output was not promoted. The first sample then
became diagnostic; do not count it as a blind test of 11c.

The final confirmation set contains 24 further document-disjoint QASPER
training-split articles: eight yes, eight no and eight unanswerable.
The labels and body evidence are existing dataset annotations, not new
independent human adjudication. Singleton labels are allowed. The seeded
selector excludes earlier question and title keys and document IDs, including
the development and first independent samples. Input and label fingerprints
were pinned before each paired run. No labels or gold paragraphs enter the
inference inputs. Apple only on the confirmation set. Full text here means
the supplied article paragraphs, not PDF layout or OCR. Selected evidence is
limited to 1,200 characters per paragraph in the harness.

## Regression

The earlier 294-question suite reran 35 polar items per path (29 QASPER
and six abstract controls), reusing 259 unaffected rows. All 36 paired
QASPER comparisons retained exact answers, their citations and positive
coverage with no newly accepted negatives. Abstract controls stayed at
18/18 exact and 0/18 false accepts. Prior provider and false-accept
failures remain on holdout, full, focused, reserved or premise depending
on the path. No change to those acceptance thresholds.

Apple and verifier controls passed 10 attribution, 12 premise, 13 semantic,
17 boundary, 12 role and 14 count checks plus citation preservation,
conflict handling, eight sourced answers and eight abstentions. Native build,
Writer/test.sh and the offline Revision-11 Research Pro candidate passed
packaging and WebKit checks with pinned verifier assets unchanged.

## Reproduction

From desktop/macos with the prior fixtures and pinned models:

- Prepare each sample with `PAPER_SET=confirm node Writer/polar-evidence.mjs`
  (also independent and polar). First-run result files are protected.
- Run `PAPER_SET=confirm PAPER_RUN=revision11c bash Writer/compare.sh papers apple`
  on a clean result path. Score with `PAPER_SET=confirm node Writer/polar-evidence.mjs revision10-apple revision11c-apple`.
  Revision 10 uses the original primary-only path. The scorer intentionally
  fails if a polarity class has no correct reference-backed answer.
- Run `PAPER_SET=evidence-regression PAPER_RUN=revision11c bash Writer/compare.sh papers verifier llama qwen apple`
  for the earlier incremental suites. Use Writer/papers.mjs with PAPER_SET
  for each QASPER set, and Writer/cross-domain.mjs for the abstracts.

Next: use separate development data to evaluate passage selection against
the retrieved but uncited evidence. Require positive and negative evidence
agreement, retained original coverage and no new unsupported claims before
another promotion attempt.
