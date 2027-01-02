# Apple-first build 28: M7 evidence reconstruction, revisions 32 and 33

**Not accepted.** The six development records are available for human
review, not verified comparisons. Both prospective tests failed the
nonzero verified-comparison gate. No evidence of improved answer accuracy
or precision. The local ARM64 Research Pro candidate is for testing only.
P1, model assets, decision thresholds and release images were not changed.

## Development result

On the earlier 36-paper screening set, the six audited cases now have
11 literal anchors and pass 22 field assertions. Each of the six has a
single highlighted source containing its full annotated rationale. Four
were already in ordinary review. Adding the other two raised the number
of papers with complete review references from 5 to 7 of 36. Neither
the references nor these field expectations are available to inference.

| PMC | Reconstruction | Why the answer is withheld |
| --- | --- | --- |
| 2848004 | Adjacent dose assignment, week 12 trough values, uncertainties, reported difference and test | Numeric order and a p-value alone are not an explicit verified comparison. |
| 3379583 | Both groups and postprandial subset | The narrower comparison cannot be applied to all measurements. |
| 3916855 | Column labels, row, marker and corresponding numbered test | Text order is not independently verified table geometry. |
| 4310883 | Periods, named group, percentage pair and test | Values have no explicit individual arm labels. |
| 4796902 | Groups and time/trials to a criterion | A proxy measure is not the direction of the requested outcome. |
| 5754508 | Exposure summary plus a separate baseline and follow-up passage | The interaction test does not establish a specific pairwise effect. |

## Boundaries

- Verification.swift keeps review records out of the answer, support
  count, score, and comparison votes. Records appear only after abstention
  and original preflight. Provider, reader and conflict vetoes remain.
  The optional record is persisted and opens its source anchors in the UI.
- The text table path only joins adjacent, already screened text with
  matching document, digest, page, section, label, extraction method and
  column. No OCR, PDF geometry or table indexing changes.
- An explicit directional comparison following a labelled percentage
  pair must repeat both groups in order and agree with the values. This
  binding still needs existing relation, original text, resolved text,
  inference and citation checks. The positive thresholds are entailment
  >= 0.90 and contradiction <= 0.10; the negative thresholds are
  contradiction >= 0.70 and entailment <= 0.30 with explicit negation.
- Revision 33 adds a review-only sentence fallback for distinct literal
  group and outcome mentions. It retains the sentence with its negation,
  lists and statistical qualifiers, without assigning numbers to groups.
  No model or answer-policy change between revisions 32 and 33.

## Independent tests

Used existing [Evidence Inference annotations](https://raw.githubusercontent.com/jayded/evidence-inference/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations/README.md)
with accepted label and reasoning, not newly commissioned adjudication.
The pinned split excludes v2 validation, both test splits, the earlier
measurement and visit reservations, and all 40 screening reservations.
In the same SHA-256 order, reserve the next 40 and then the following 36
IDs. Apply the existing document, normalized question, long paragraph
prefix, unique literal offset, and label agreement filters. Freeze input
and label hashes in Writer/ei-evidence.rb before each prospective run.
One article and one question per case. Inputs are indexed text, with
paragraphs as surrogate pages, not PDF, OCR or library-wide tests.

| First prospective run (Apple and verifier-only agree) | Articles | Full reference retrieved | Cleared screening | Candidate on reference | Verified |
| --- | ---: | ---: | ---: | ---: | ---: |
| Revision 32, ei-structure | 39 | 36 | 15 | 6 | 0 |
| Revision 33, ei-records | 34 | 32 | 16 | 7 | 0 |

Neither prospective run produced a structured record. Ordinary review
had 11 complete references on each set. After inspecting the first set,
the revision 33 Apple replay produced two review records there: one
contained the full rationale, one cited a different multi-test passage.
Neither added a full reference over ordinary review. This replay is
development evidence, not an independent gain. On the new 34, the scorer
returned nonzero for no verified comparisons. Zero answers makes precision
undefined, not perfect. No holdout label changes or threshold tuning.

The remaining seven candidate passages on the final holdout include
unnamed groups, concatenated table cells, multiple dose schedules, a
negative treatment description, an implicit comparator, and a responder
threshold. The next experiment should separately verify arm definitions,
population, endpoint and estimate provenance before inference, with a new
reserved cohort. Do not count review suggestions as successful answers.

## Regression checks

- On Apple, revisions 32 and 33 matched on primary retrieval, extra and
  context passages, review sources, provider decisions and verdicts for
  all 109 questions in the three sets. Revision 32 also matched revision
  31 on the earlier 36 and the first 39. Revision 32 ran the 36 and 39
  with verifier only as well. Revision 33 ran the 34 in both modes.
- On the eight earlier cohorts, recomputed trial contexts and attribution
  with archived revision 31 Apple passages and screening decisions.
  Candidate and binding counts matched per passage on all 3,355 evaluated
  passages in 232 papers. Three revision 33 records had locatable anchors.
  This was not a fresh reader, retrieval, or model run on those 232.
- Revision 32: 216 academic and 160 PubMedQA Apple replays; 35 affected
  regression questions on Apple, verifier-only, Llama and Qwen. No
  answer, source, polarity, provider or alternate citation changes.
  Six affirmative results and two additional citations retained. The
  other 259 questions were not rerun. Revision 33 reran the 80-question
  Apple group containing the only archived trial-candidate trace from
  those replays, with no changes.
- Revision 33 Apple and verifier-only: 35 reconstruction controls, five
  percentage direction checks and end-to-end proxy abstention passed.
  Retained 40 comparison checks, 18 unsafe links, 29 measurement checks,
  17 attribution checks, 275 earlier polar checks, 8/8 exact sourced
  answers and 8/8 required abstentions. No paired-control errors.
- ARM64 build, Writer/test.sh, pinned model verification, offline packaged
  WebKit tests and strict ad-hoc signature verification passed. No new
  Word automation or manual GUI navigation test was performed.
  Candidate: .build/Apple-first/Revision-33/Ryzomatic Research Pro.app.

## Reproduction

Use the pinned inputs from revision 31. List article files with
`PAPER_SET=ei-structure ruby Writer/ei-evidence.rb --files` and repeat
for ei-records. Put the corresponding pinned annotations/txt_files in
Writer/evaluation with the ei- prefix. Materialize each cohort in order
without --files. Run names label archives; they do not select a runtime.
Use unused run names to avoid overwriting first runs.

```sh
PAPER_SET=ei-records PAPER_RUN=revision33 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-records ruby Writer/ei-evidence.rb revision32-apple revision33-apple revision33-verifier
PAPER_SET=ei-structure ruby Writer/ei-evidence.rb revision31-apple revision32-apple revision32-verifier revision33-apple
PAPER_SET=ei-screen AUDIT_STRUCTURE=1 ruby Writer/ei-evidence.rb revision33-apple
PAPER_SET=structure-replay bash Writer/compare.sh papers verifier
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
```

The three academic scoring commands intentionally remain failing until
the verified-comparison gate is satisfied.
