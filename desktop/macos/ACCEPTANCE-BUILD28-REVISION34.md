# Apple-first build 28: M7 cross-passage links, revision 34

**Not accepted.** Two additional study links were useful on development
papers. Neither increased complete reference coverage. No new links or
verified comparisons on the independent holdout. No precision, accuracy
or refusal improvement demonstrated. No release or P1 changes.

## Implementation

- Research.swift reconstructs whole text sentences only across gapless
  chunks with matching book, digest, page, column, label, section and
  extraction method. It preserves source UTF-16 offsets and excludes
  scanned text, table cells and captions. Numeric enrollment sentences
  absorbed by the tokenizer retain their own start positions.
- Verification.swift matches allocation and result passages within that
  scope. A record retains the source population, both arm spellings,
  definitions, endpoint, original statistic context, and explicit labelled
  estimates when available. Supported estimate forms include percentages,
  counts with percentages, and selected same-unit values. It does not
  assign numbers by position. Conflicting populations and assignments,
  unconfirmed shortcuts and mixed scopes can prevent a link.
- An assignment, a group reference, a p-value, or a proxy outcome cannot
  establish a direction. After abstention, a review path requires anchored
  passages, individual screening (only name and quantity gaps are eligible
  for review) and strict joint screening. No group-level estimate is assigned
  to individual outcomes in a list. Existing review records remain separate.
- Previously missing explicit comparisons can enter the existing verifier
  with their assignment. Direction must bind independently in the original
  result. Direct evidence, definition, joint preflight, original and resolved
  inference, conflict, citation, and reader gates remain in force. No
  changes to the positive (entailment >= 0.90, contradiction <= 0.10)
  or negative (contradiction >= 0.70, entailment <= 0.30 with local
  negation) thresholds. Study records persist and have clickable sources.
- Limitations: the matcher relies on explicit language, recognizable
  population labels, a limited set of numeric formats and exact endpoint
  wording. These checks do not establish that every subgroup, analysis
  population, or trial in a paper is the same. Records are for inspection.

## Fresh test

Used the pinned [Evidence Inference annotations](https://raw.githubusercontent.com/jayded/evidence-inference/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations/README.md)
with validated labels and reasoning, not new human adjudication. Reserved
the remaining 34 IDs after revision 33's exclusions and the first 116
ordered screening reservations. Existing ID, normalized question and
paragraph-prefix, unique literal offset and agreement filters left 31
distinct articles with one question each: 10 higher, six lower and
15 nonsignificant. Froze the article and label hashes before implementation.
Labels and reference locations were not passed to Swift. Paragraph indices
are surrogate pages, not a PDF, OCR or whole-library evaluation.

| Reference stage, out of 31 | Rev 33 Apple | Rev 34 Apple | Rev 34 verifier |
| --- | ---: | ---: | ---: |
| Complete reference retrieved | 29 | 29 | 29 |
| At least one matching passage clears screening | 12 | 12 | 12 |
| Candidate on the reference | 7 | 7 | 7 |
| Complete reference in review | 11 | 11 | 11 |
| New cohort records | n/a | 0 | 0 |
| Verified comparisons | 0 | 0 | 0 |

The academic scorer exits nonzero for no verified comparisons. Zero
published comparisons cannot establish precision. Only two annotated
passages had both literal arm labels; one also had the full endpoint.
The seven candidate cases included a truncated comparator, a list of
outcomes, a compound toxicity endpoint, a paraphrased endpoint with
unnamed groups, coverage strata with interquartile ranges, multiple
test statistics for different measurements, and multiple activity codes.
These are post-test observations, not revised labels. Do not reuse this
holdout as fresh validation. The current held-out split is exhausted.

## Regression results

- Repeated Apple on ei-screen, ei-structure and ei-records (109 papers).
  Retained all previous structured records, retrieval ordering, review
  sources, provider decisions and verdicts. The six development rationales
  and 22 field checks passed. Complete review references remained 7/36,
  11/39 and 11/34. Verified comparisons remained zero.
- New links on PMC5518919 (population and treatment arms, 79 adults,
  9 [23%] versus 10 [26%], responder threshold retained) and PMC4223523
  (randomized groups and secondary outcome list, no individual estimate).
  Both result anchors contain the complete reviewed rationale. These
  are post-run development checks, not independent successes.
- Recomputed attribution on archived revision 31 Apple inputs for eight
  earlier cohorts: 232 papers, 3,355 evaluated passages. Same candidate
  and binding counts, three existing locatable review records, no new
  cohort paths. This replay does not rerun model inference.
- Replayed window-second on Apple: all 80 matched revision 33 for answer
  text, sources, polarity, alternatives and provider decisions. No full
  Llama, Qwen or unrelated regression suite rerun.
- Both Apple and verifier-only passed cross-passage controls including
  reversed values, source offsets, page scope, abbreviation conflict,
  cross-document rejection, persistence and 11 unsafe joins. Retained
  35 reconstruction, five direction and 275 attribution controls, 8/8
  exact sourced answers and 8/8 required abstentions.
- ARM64 build, native and offline Writer/WebKit checks, pinned model
  verification, packaged WebKit checks and strict ad-hoc signature passed.
  Test app: .build/Apple-first/Revision-34/Ryzomatic Research Pro.app.
  No DMGs, notarization or changes to the P1 worktree.

## Reproduction

Use revision 33's pinned inputs and archives in Writer/evaluation. List
the new files with the first command and obtain the corresponding pinned
annotations/txt_files with ei- prefixes. Run names label archives and
do not change the runtime. Use new names to avoid overwriting first runs.

```sh
PAPER_SET=ei-cohort ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-cohort ruby Writer/ei-evidence.rb
PAPER_SET=ei-cohort PAPER_RUN=revision34 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-cohort ruby Writer/ei-evidence.rb revision33-apple revision34-apple revision34-verifier
PAPER_SET=structure-replay bash Writer/compare.sh papers verifier
PAPER_SET=window-second PAPER_RUN=revision34 bash Writer/compare.sh papers apple
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
```

Repeat the Apple and scoring commands on the three development sets.
Use AUDIT_STRUCTURE=1 and AUDIT_COHORT=1 for later runs of those sets.
The next independent evaluation needs a new document source or split
and distinct annotations of arm identity, population, time and statistics.
