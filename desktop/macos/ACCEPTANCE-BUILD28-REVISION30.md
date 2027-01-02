# Apple-first build 28: M7 measurement identity, revisions 29-30

**Acceptance failed.** Final revision 30 retrieved complete evidence on all
24 untouched follow-up papers but verified no comparisons. No numerical
decision threshold, provider veto, model or P1 code changed. The local Pro
candidate is for testing only. No DMG or release was promoted.

## Change

- Separate endpoint label, reporting unit and visit during binding. Match
  unambiguous hour, day, week, month and year notation, including a leading
  time clause and reordered labels such as "at week 6" and "at 6 weeks".
  Do not equate a timed endpoint with a change from baseline, or "at" with
  "after", "by" or "over" when binding an answer.
- Recognize common unit notation including spacing, micro symbols and
  blood-pressure units. For the supported paired numeric form require
  consistent units, explicit significance, finite values and agreement
  between the stated direction and the numerical order. No conversion
  between scales, or between mass and molar concentrations. This is not a
  general dimensional-analysis engine or support for arbitrary endpoints.
- Handle abbreviations defined before or after a full name, check initials
  and reject conflicting definitions. For review, distinguish the analyte
  attached to a peak, trough, time-to-peak or area measurement from a
  treatment or another substance mentioned in an analogy. No inference
  from numeral proximity or from a similar abbreviation alone.
- Revision 29 mistakenly removed a complete reference from ordinary review
  on the 33-paper sample: a report gave multiple assessment days. Revision
  30 permits an ordinary review suggestion when the requested number and
  time unit occur among the visits. This exception does not authorize
  cross-section links, reports or yes/no answers. The lost reference was
  restored. Wrong-visit-only evidence is still rejected.
- Original preflight, literal anchors, raw and resolved inference, linked
  evidence check and conflict handling remain. Positive: entailment >= 0.90
  and contradiction <= 0.10. Negative: explicit local negation, contradiction
  >= 0.70 and entailment <= 0.30. A null finding is not proof of no effect.

## Independent validation

Used [Evidence Inference's pre-existing doctor annotations](https://raw.githubusercontent.com/jayded/evidence-inference/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations/README.md),
not new adjudication. V1 validation minus both test splits and V2 validation.
Exclude previous article IDs, prompt and paragraph-prefix overlaps. Require
valid reasoning and label, an agreed direction and one unique verbatim
reference at the annotated offset per paper. Writer/ei-evidence.rb checks
frozen input and label digests. The app sees text, ID and question only.
Text lines stand in for pages: not PDF, OCR or library-wide selection.

| Set | Complete retrieval | Ordinary review | Verified reports |
| --- | ---: | ---: | ---: |
| Earlier five cohorts, 141 | 122 | 37 | 0 |
| Multisentence, 33 | 28 | 6 | 0 |
| Visit/endpoint wording, 34 | 33 | 8 | 0 |
| Untouched follow-up, 24 | 24 | 6 | 0 |

A complete hit requires a single literal passage containing the full
annotated span on the correct line. Review and retrieval are not answers.
The 33-paper set came from the first 40 eligible IDs in a frozen ordering.
The 34-paper set came from a separate question-wording selection outside
all 40 IDs; it allows single-sentence evidence. These two tests of revision
29 became regression sets after inspection. On revision 30 the 34-paper
set had eight top-ranked full review references, up from seven, with eight
total unchanged. Do not pool development results with the last holdout.

The next 24 papers in that independent ordering were reserved before
correcting the ordinary review rule. Ten lower, six higher and eight null
labels. Both Apple and the verifier-only path on revision 30 retrieved
24/24 complete references (18/24 before the existing context
search). No new retrieval gain versus the revision 29 Apple baseline.
Ten questions had no surviving passages after early screening. Across the
24 papers, 34 candidate entries were vetoed by the reader, 770 stopped at
preflight and 87 at attribution. Four papers had possible role matches;
none yielded a bound report. Three annotated spans repeated the complete
endpoint wording. No verified answers means precision is undefined.

## Checks and limits

- Both Apple and verifier-only passed 29 measurement controls, explicit
  forward/reverse alias and conflict tests, required literal selection,
  wrong-visit refusal and mixed-visit review-only checks. Retained 40
  comparison controls, 18 unsafe-link refusals, 275 attribution controls,
  8/8 paired sourced answers and 8/8 abstentions.
- Unit coverage in the papers is limited. Only one prompt in the 34-paper
  set explicitly named a recognized unit/percentage. A separate notation
  probe extracted unique unit strings per paper immediately after a digit
  in the first 67 annotated references. The 25 examples from 22 papers
  covered only %, mmol/L, kg and pg/mL. TrialMeasurement recognized all 25
  parenthesized vs "in" forms including slash spacing and rejected all 25
  substituted forms (percentage points, umol/L, g and ng/mL respectively).
  These are constructed parser checks, not 25 independently labeled answers.
- All 232 Apple trial inputs retained primary, supplement and context
  excerpts, binary outcomes and provider status vs revision 28 for the
  earlier 141 and initial 33, revision 29 for the other two samples. No
  complete annotated references lost from ordinary review. Suggestions
  are not identical: one paper lost two specific highlights but kept
  their passage; a non-reference suggestion on another paper dropped out.
  On the earlier 29, the compound's Cmax retained its direct link and
  both metabolite-only distractors were removed. Counting linked reviews,
  complete references rose from 4 to 5. No verified verdict was added.
- Replayed 216 academic questions and 160 PubMedQA questions on Apple;
  35 affected polar questions of the 294-question suite each on Apple,
  verifier-only, Llama and Qwen. No change vs revision 28 in answer text,
  primary sources, polarity, provider status or alternatives. The other
  259 questions were not rerun. Earlier six affirmative verdicts and two
  additional citations retained.
- Native arm64 build, Writer/test.sh, pinned verifier checks, network-denied
  packaged WebKit tests and strict ad-hoc signature verification passed.
  Local test app: .build/Apple-first/Revision-30/Ryzomatic Research Pro.app.

Next audit the preflight reason for each annotated result, then evaluate
whether independently anchored trial definitions and results jointly
identify both arms and the measured quantity. Do not count retrieval as
entailment or lower the gates to recover coverage.

## Reproduction

Use the earlier paper archives and pinned files described in revision 28.
Add annotations/splits/ev1_validation_article_ids.txt with the local ei-
prefix. In order use ei-measure, ei-visits and ei-followup. List the
required texts with --files and fetch them from annotations/txt_files at
the same pinned commit with ei- prefixes. The runner refuses overwrites.
Run names are archival labels, not source switches.

- PAPER_SET=ei-followup ruby Writer/ei-evidence.rb
- PAPER_SET=ei-followup PAPER_RUN=revision30 bash Writer/compare.sh papers apple verifier
- PAPER_SET=ei-followup ruby Writer/ei-evidence.rb revision29-apple revision30-apple
- PAPER_SET=ei-followup ruby Writer/ei-evidence.rb revision30-verifier
- For earlier sets run Apple and compare to the baseline indicated above.
  The first 67 papers also ran on verifier-only at revision 29. The scorer
  intentionally returns nonzero on zero verified comparisons.
- Repeat the revision 25 window replays with PAPER_RUN=revision30; run
  bash Writer/compare.sh verifier and bash Writer/compare.sh apple-strict.
