# Apple-first build 28, revision 26: M7 trial comparisons

**Not accepted.** The new comparison path works on controlled evidence, not
yet on the independent papers. No verified outcomes on the fresh cohort.
This is a local Research Pro test candidate, not an installer or release.
Writer worktree only. No P1 integration, new model or threshold change.

## Binding and evidence rules

- A typed comparison keeps the intervention, comparator, outcome and
  requested direction separate. Directly named groups or an explicit
  assignment in the preceding sentence can establish the order. Reverse
  the observed direction when the arms are reversed. Preserve doses and
  timepoints. Do not join across a newline. Reject ambiguous assignments,
  alternative endpoints and conflicting explicit results.
- A significant difference is not necessarily a causal effect. A null
  result is reported as no significant difference, not equivalence or
  "no effect". Numbers alone cannot establish significance. In the paired
  percentage form the numeric ordering must agree with the statement.
- Preserve reader vetoes and preflight, check the literal citation and
  the resolved relation, and require separate inference on the original
  quotation and the normalized comparison. Positive: entailment >= 0.90,
  contradiction <= 0.10. Negative: explicit local negation, contradiction
  >= 0.70 and entailment <= 0.30. A causal yes requires an explicit
  matching assertion and a separate inference check. No negative binary
  verdict from a null comparison. Additional windows still need a pair.
- Weaker shared-role matches can provide anchored review suggestions.
  These extend the review list, not the underlying retrieval pool or the
  set of answers. No credit as evidence for a published verdict. Record
  candidate counts, bindings and passage rejection stages separately.

## Independent retest

Used the existing physician-reviewed [Evidence Inference annotations](https://raw.githubusercontent.com/jayded/evidence-inference/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations/README.md).
Not new human adjudication. After excluding the v2 test split, skip all 36
v1 IDs reserved in revision 25 and take the next 42 in the same hash
ordering. Retain 33 distinct papers with valid labels and reasoning, a
unique multisentence body span and agreed direction. Exclude prior paper
IDs, normalized prompt matches and long paragraph-prefix matches. Freeze
input and reference hashes before inference. No fitting to the held-out
examples. One question per paper, 11 higher, 6 lower, 16 nonsignificant.
The app saw only ID, full text and neutral question, not labels or spans.
The text-line pages do not test PDF extraction, OCR or document selection.

| Cohort | Complete retrieval r25 / r26 | Complete review r25 / r26 | r26 possible roles | r26 verified |
| --- | ---: | ---: | ---: | ---: |
| Earlier 26, Apple | 24 / 24 | 5 / 7 | 5 | 0 |
| Earlier 29, Apple | 24 / 24 | 3 / 4 | 12 | 0 |
| Fresh 33, Apple | 27 / 27 | 5 / 6 | 8 | 0 |
| Same fresh 33, verifier only | n/a / 27 | n/a / 6 | 8 | 0 |

A complete hit requires the full annotated span in a single passage on
the correct source line, not a union of excerpts. Every checked quote
matched its UTF-16 offset. Primary and supplemental entries were unchanged;
no lost complete reference in expanded retrieval or review. Review lists
can be longer. On fresh Apple, top-three complete review rose from 4 to 5.
The original primary and supplemental passages alone had 19/33 complete
references; the gain to 27 was already present in revision 25. The earlier
29 retain one Apple provider decline. Neither fresh run had a provider
decline. Zero published comparisons means precision is undefined, not 100%.

## Failure analysis

- Both fresh runs: 1,251 raw entries, 1,242 after context deduplication.
  A reader contradiction blocked 38 entries; 780 failed preflight and
  424 stopped at attribution. Nine papers had no remaining candidates
  past screening. Eight had tentative role matches, two had a review
  anchor containing or contained in the reference on the same line.
  No complete relation reached the two inference thresholds. This is
  not evidence that changing confidence cutoffs would help.
- A post-run diagnostic normalized case, punctuation, spaces and initial
  articles. Only 3/33 annotations contained the full intervention label,
  8 the comparator and 9 the endpoint. Two contained both arm labels and
  none all three. Only four papers had all three full labels together in
  any retrieved passage, seven anywhere in the article. This diagnostic
  measures literal naming, not whether the scientific answer is knowable.
- Next: validate document-local links from treatment definitions to
  group IDs, abbreviations and measured endpoints across methods and
  results. Require independently anchored assignments and outcome evidence;
  audit preflight rejections separately. Keep the present vetoes, rerun
  these examples as development cases and reserve a new holdout.

## Regression and packaging checks

- Apple and verifier-only: 40 structural comparison controls, 8/10
  supported examples accepted; two reversals below threshold withheld.
  Conflicts vetoed, numeric-only evidence review-only. 275 attribution
  controls, 8/8 paired sourced answers, 8/8 refusals, no wrong sources.
- Replayed 216 prior academic and 160 PubMedQA questions on Apple. Replayed
  the 35 affected polar rows of the 294-question suite on Apple, verifier,
  Llama and Qwen. The other 259 rows were not rerun. No change to archived
  answer text, source IDs, polarity, provider blocks or alternatives versus
  revision 25. Six previous affirmative verdicts retained; still no
  verified negatives on the earlier polar cohorts.
- Native arm64 build, Writer/test.sh, packaged WebKit with network denied,
  pinned model checks and strict ad-hoc signature verification passed.
  Candidate: .build/Apple-first/Revision-26/Ryzomatic Research Pro.app.

## Reproduction

Follow the pinned inputs in ACCEPTANCE-BUILD28-REVISION25.md. Keep prior
paper inputs and first-run archives in Writer/evaluation. Use
`PAPER_SET=ei-binding ruby Writer/ei-evidence.rb --files` to list the
additional article texts, then run without --files to build frozen inputs.
Archive the r25 runtime baseline first; run labels do not change code.

- `PAPER_SET=ei-binding PAPER_RUN=revision26 bash Writer/compare.sh papers apple verifier`
- `PAPER_SET=ei-binding ruby Writer/ei-evidence.rb revision25-apple revision26-apple`
- `PAPER_SET=ei-binding ruby Writer/ei-evidence.rb revision26-verifier`
- Repeat the Apple run and comparison for ei and ei-blind. The scorer exits
  nonzero on all three cohorts because no verified comparisons were issued.
- Run the revision 25 replay commands with PAPER_RUN=revision26, plus
  `bash Writer/compare.sh verifier` and `bash Writer/compare.sh apple-strict`.
