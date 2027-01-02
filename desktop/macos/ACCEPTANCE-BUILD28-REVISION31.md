# Apple-first build 28: revision 31, M7 screening and attribution

**Not accepted.** Neither Apple nor verifier-only produced a verified
comparison on the new 36-paper cohort. No verified-answer gain, and no
change to ordinary review reference coverage there. Zero published answers
does not establish high precision. No model, decision threshold, P1 or DMG
changes. This is a local Research Pro test candidate.

## Changes

- Record each original preflight failure, downstream stop and missing role
  on the passage trace. The scorer checks source order, book and page
  before associating a trace with an independently marked reference. A
  raw veto is retained even when the passage is also available for review.
- A second screening pass can find a review-only literal sentence when
  spelling differs (a written number and a time unit, a compact unit,
  or spacing of an AUC interval). It requires matching roles, endpoint
  and measurement, preserves proper-name case and reruns strict screening.
  It cannot create an answer. Conflicts, provider declines and unrelated
  vetoes cannot enter this path.
- Resolve explicit intervention/control assignments and plural initialisms
  only with an anchored definition. For an omitted dose, a structurally
  bound result plus a separately screened joint excerpt may be linked for
  review. Individual screening failures still prevent a report.
- Recognize reversed group order, arm-first and outcome-first contrasts,
  and different syntactic forms of explicit null findings. A complete
  comparison can link to a direct significance statement in the next
  sentence, not across a newline or unrelated sentence. Numeric ordering
  alone is insufficient. Inference still uses the original literal text
  and a separate resolved statement. Direction is not causality and
  nonsignificance is not equivalence.
- Decision gates: entailment >= 0.90 and contradiction <= 0.10 for a
  positive; contradiction >= 0.70 and entailment <= 0.30 with local
  negation for a negative. Original citation, conflict and reader vetoes
  remain mandatory.

## Independent test

Used the existing physician-reviewed [Evidence Inference labels and passages](https://raw.githubusercontent.com/jayded/evidence-inference/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations/README.md),
not new human adjudication. Subtract both test splits and v2 validation
from v1 validation. Remove all 40 reserved measurement IDs and the first
58 ordered visit IDs, then take 40 IDs ordered by SHA-256 of screen31:
and the article ID. Apply the existing ID, normalized question, long
paragraph-prefix, valid label and reasoning, consensus and unique literal
offset checks. One prompt per article; 36 remained: 11 higher, eight
lower and 17 nonsignificant. Hashes were frozen before inference. The
app did not receive annotations, decisions or reference locations. The
benchmark uses individually indexed articles with lines as surrogate
pages, not PDF, OCR or a whole-library search.

| Stage on the same 36 papers | Apple | Verifier only |
| --- | ---: | ---: |
| A single passage contains the full reference | 32 | 32 |
| At least one such passage passes preflight | 12 | 12 |
| Such a passage contains a possible comparison | 6 | 6 |
| Fully bound comparisons on those passages | 0 | 0 |
| Verified reports anywhere | 0 | 0 |

Both paths returned five full references in ordinary review. The 57
passage occurrences containing a full reference stopped at name checks
(19), date/quantity/unit checks (18), or attribution (20). Occurrences
overlap; the table instead counts distinct papers. The previous Apple
runtime on the same 36 retrieved 32, reviewed five and verified none.
The previous 24-paper follow-up set retained 24 complete references;
seven cleared screening and one yielded a candidate on the reference.

## Post-test audit

The following notes are about what the six annotated excerpts support,
not a revision to their labels. They were inspected only after freezing
the implementation and collecting both new runs.

| PMCID | Attribution issue observed in the excerpt |
| --- | --- |
| 2848004 | Paired FEV1 measurements with a p-value; the requested dose and regimen need a separate arm-definition anchor. |
| 3379583 | Both arms changed; the explicit between-arm contrast is for a narrower postprandial endpoint. |
| 3916855 | A significance footnote does not itself identify the row, treatment, endpoint and direction. |
| 4310883 | A before/after contrast is implied, but the two percentages are not explicitly assigned to both named arms. |
| 4796902 | Time and trials to a criterion are not automatically interchangeable with the direction of the criterion itself. |
| 5754508 | An exposure response and associated correlations are not an explicit comparison with the requested control. |

Next validate an evidence record containing each arm's independently
anchored definition, corresponding value, exact endpoint, visit and the
actual between-arm contrast. Keep within-arm changes, subgroup-only
results and isolated table footnotes separate. Test on a new cohort;
do not adjust thresholds on these six examples.

## Preservation and verification

- All 232 earlier Apple trial papers retained their primary, supplementary
  and context passages, prior ordinary review citations, provider decisions
  and verdicts. Complete references: 207 in retrieval and 57 in ordinary
  review. The additional linked reference on the earlier 29 was retained.
  No additional verified outcomes. The spelling rescue worked on the
  controlled example but did not add a real-paper review citation.
- Replayed 216 earlier academic questions and 160 PubMedQA questions on
  Apple. Replayed the 35 affected polar rows of the 294-question suite on
  Apple, verifier-only, Llama and Qwen. The other 259 rows were not rerun.
  No changes in archived text, primary source IDs, polarity, provider
  blocks or alternate citations. Six affirmative results and two additional
  citations retained on the earlier academic replays.
- Both Apple and verifier-only: 17 new attribution controls passed. Four of
  eight supported examples produced verified reports. Exact review-only
  spelling and cross-page dose controls passed; wrong dose, name, endpoint
  and visit controls withheld. Retained 40 comparison, 18 unsafe-link, 29
  measurement and 275 prior attribution checks, 8/8 sourced answers and
  8/8 abstentions.
- ARM64 build, Writer/test.sh, pinned offline models, packaged WebKit with
  network denied and strict ad-hoc signature verification passed.
  Candidate: .build/Apple-first/Revision-31/Ryzomatic Research Pro.app.

## Reproduction

Use revision 30's pinned dataset and prior inputs in Writer/evaluation.
List article filenames with the first command; retrieve the corresponding
annotations/txt_files articles at the same commit with local ei- prefixes.
Run names identify archives and do not switch source versions. Archive
the prior runtime before testing the candidate. The first-run files
cannot be overwritten by the runner.

- PAPER_SET=ei-screen ruby Writer/ei-evidence.rb --files
- PAPER_SET=ei-screen ruby Writer/ei-evidence.rb
- PAPER_SET=ei-screen PAPER_RUN=revision31 bash Writer/compare.sh papers apple verifier
- PAPER_SET=ei-screen ruby Writer/ei-evidence.rb revision30-apple revision31-apple
- PAPER_SET=ei-screen ruby Writer/ei-evidence.rb revision31-verifier
- Repeat Apple on ei, ei-blind, ei-binding, ei-links, ei-sections,
  ei-measure, ei-visits and ei-followup. The scorer exits nonzero on
  each set because no verified comparisons were issued.
- Repeat the revision 25 window replays with PAPER_RUN=revision31. Run
  bash Writer/compare.sh verifier and bash Writer/compare.sh apple-strict.
