# Apple-first build 28: M7 across sections, revisions 27 and 28

**Acceptance failed.** The latest app is a test build. It can link explicit
definitions in controlled trials, but issued no verified comparisons on the
independent retest. This is not a precision gain. Kept P1 separate; no DMGs,
model changes, installation or release.

## Runtime

- Build an ephemeral glossary per selected indexed document and digest,
  limited to the current page scope. Take explicit long-form definitions,
  treatment assignments and named trial arms, including randomization
  statements. Resolve a group through a defined short form. Preserve
  dose and timepoint text. Reject conflicting mappings, unknown arm
  assignments, mixed versions and ambiguous anchors. No new links to
  scans, table cells, figures, references or captions.
- Search indexed passages for these names in addition to the original
  retrieval pool. Keep literal result text and separate exact definition
  anchors. A disclosure in the research finding opens those citations.
  A definition is not a second independent observation.
- Existing reader and provider vetoes remain. A missing-name preflight
  failure can only produce a **review** link if the combined original
  excerpts pass screening. It cannot authorize a report. A verified link
  requires the result and definitions to pass separately, the original
  and resolved comparison checks and a further inference on the quoted
  evidence together. Positive limits remain entailment >= 0.90 and
  contradiction <= 0.10. Negative limits remain contradiction >= 0.70,
  entailment <= 0.30 with explicit local negation. No causal answer
  from a numerical difference or a null comparison.
- Revision 28 restricts linked review suggestions to the specific endpoint
  terms, not generic words like rate, score or change. Common event-word
  variants and a following explicit significance sentence are for review
  only. Hyphenated arm suffixes can be resolved without stripping doses.

## Independent data

Used [Evidence Inference's pre-existing doctor annotations](https://raw.githubusercontent.com/jayded/evidence-inference/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations/README.md),
not new human adjudication. Only approved reasoning and labels, a unique
literal multi-sentence span at its annotated offset, consensus on direction,
one prompt per paper. Duplicated article IDs, normalized questions and
long paragraph prefixes excluded. Frozen hashes in Writer/ei-evidence.rb.
The Swift runner sees ID, text and question, not annotations or labels.
Articles were indexed individually using text lines as surrogate pages.
Different lines do not prove different named sections. Named Methods and
Results, page scope and edition boundaries were tested separately with
controlled evidence. These tests are not PDF or OCR validation.

1. The initial retest used the remaining 37 eligible v1 test IDs outside
   v2 test and the first 78 reserved IDs. One upstream file was empty;
   30 passed all filters (21 null, six lower, three higher). Both Apple
   and verifier-only found nine papers with recognized definitions. One
   paper had cross-page suggestions. Both arms were correctly identified
   but a generic rate matched incidence instead of mortality. No verified
   report. This set became development data after that review.
2. The corrected build was frozen for 23 new v2 validation articles
   (11 null, four lower, eight higher) selected from 29 eligible IDs after
   excluding both test splits. Apple and verifier-only each found five
   papers with relevant definitions, ten with possible role matches,
   zero surfaced paths and zero verified reports. The isolated Apple
   baseline before correction had a review path aligned to a reference
   on one paper; revision 28 withheld it (PWVc in the prompt, PWV in
   the text). That is a loss in intermediate review coverage. The ordinary
   list of complete references was unchanged. No new tuning on this set.

## Measurements

| Apple sample | Full span in retrieval | Full span in ordinary review | Definition found | Verified |
| --- | ---: | ---: | ---: | ---: |
| Previous 26 | 24 | 7 | 6 | 0 |
| Previous 29 | 24 | 4 | 5 | 0 |
| Previous 33 | 27 | 6 | 8 | 0 |
| First 30, replay | 28 | 12 | 9 | 0 |
| Final 23, independent | 19 | 8 | 5 | 0 |

A hit requires one passage containing the complete annotated rationale on
the right source line. Review is not an answer. The original primary,
supplemental and context lists were identical, all ordinary review citations
retained, no changed binary verdicts or provider blocks vs revision 26
(revision 27 for the final 23). One Apple provider block on the previous 29
and one on the first 30. No new complete hits from the extra retrieval.
All stored anchors and offsets checked against source text. On one earlier
paper the linker found an abbreviation and a relevant measurement but also
suggested measurements of a different analyte. These suggestions were not
accepted answers. Do not promote the build.

Next test the identity of the measured variable separately from the
treatment, using explicit local endpoint definitions, aliases, units and
timepoints. Validate any provisional short-form equivalence independently;
do not treat substring similarity as proof. Require measurable verified
coverage and independently matched citations before integration.

## Verification

- Apple and verifier-only: 40 structural comparison controls, 18 unsafe
  cross-section links rejected, endpoint and timing tests, persistence
  and scoped retrieval, 275 attribution checks, 8/8 sourced answers and
  8/8 abstentions. The all-short-form controlled case produced a linked
  review path, not a verified report. The ordinary comparison controls
  retained 8/10 supported cases; two reversals below cutoff withheld.
- Apple: 216 earlier academic questions and 160 PubMedQA questions.
  The 35 affected polar rows of the 294-question regression suite ran
  across Apple, verifier-only, Llama and Qwen. The other 259 were not rerun.
  Direct comparison with revision 26: no changes in archived answer text,
  primary sources, polarity, provider status or alternatives.
- ARM64 build, Writer/test.sh, packaged WebKit under network denial, pinned
  verifier checks and strict ad-hoc signature verification passed. Test
  candidate only: .build/Apple-first/Revision-28/Ryzomatic Research Pro.app.

## Reproduction

Use revision 26's pinned inputs and earlier archives. Add
annotations/splits/ev2_validation_article_ids.txt locally with the ei-
prefix. For ei-links and then ei-sections, run the cohort script first
with --files, retrieve those pinned annotations/txt_files articles under
Writer/evaluation with ei- prefixes, then run without --files. Run names
are archival labels, not source switches. Preserve the first-run outputs.

- PAPER_SET=ei-sections ruby Writer/ei-evidence.rb
- PAPER_SET=ei-sections PAPER_RUN=revision28 bash Writer/compare.sh papers apple verifier
- PAPER_SET=ei-sections ruby Writer/ei-evidence.rb revision27-apple revision28-apple
- PAPER_SET=ei-sections ruby Writer/ei-evidence.rb revision28-verifier
- Repeat the Apple run for ei, ei-blind, ei-binding and ei-links, comparing
  revision26-apple to revision28-apple. All comparison scorers exit nonzero
  because no verified reports were issued. Run the window replays from
  revision 25 using PAPER_RUN=revision28.
