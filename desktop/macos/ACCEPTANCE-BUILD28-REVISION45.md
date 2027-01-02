# Apple-first build 28: M7, revision 45

**Hold.** A new full-reference review link, not a new verified answer.
Local ARM64 test candidate only. No release promotion, DMG rebuild or
push. P1 was kept independent.

## Matching changes

- Keep hyphenated initialisms distinct from unhyphenated strings. Match
  initials against a complete definition in the same scoped document;
  retain the literal treatment name and reject conflicting expansions.
  No guessed drug names, spelling repairs or dose substitutions.
- A sentence sharing one comparison pair across two endpoints can enter
  ordinary evidence scoring only with separate explicit significance
  predicates and one matching endpoint. Preserve the complete raw source
  for inference. Do not infer a causal verdict from an arm comparison.
- For a list of measurements with the same pair, require both names on
  the first pair and explicit ordering ("respectively") on subsequent
  pairs. Check units, percentage bounds, distinct labels, and a separate
  valid test inside each clause. Reverse values with treatment order.
  These measurements are for review, not verification.
- For shortened treatment-group labels, require two distinct identifying
  words in one full allocation and a matching endpoint or its sourced
  definition. Require both fractions to reproduce the printed rates and
  a compatible null test. Keep the printed pair together. For a shortened
  final measurement with multiple tests, require an independent statement
  with the same arms in the same order, full endpoint and direction.
  Retain only the local estimate and test, alongside the full sentence.
- Imported text can split off a figure citation. Use adjacent text
  paragraphs only to confirm the exact figure-label and closing boundary;
  never stitch evidence across a gap or assign the figure's contents.
  This path is limited to review. No PDF layout or P1 changes.
- Separate local and combined preflight; no conversion of contextual
  reviews into votes. Retain provider declines, conflicts, raw and
  resolved checks, positive entailment >= 0.90 and contradiction <= 0.10;
  negative requires local negation, contradiction >= 0.70 and entailment
  <= 0.30. No research model or calibration changes.

## New full texts

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations),
ev1 test excluding ev2 test. Selected 24 unfetched articles in fixed
SHA-256 order ("contrast45:<stratum>:<PMCID>"), excluding the previously
known empty source. Eight screened for abbreviations in treatment names
or rationales, eight for three or more numbers in a rationale, and eight
from the remaining pool. These are sampling proxies, not independent
annotations of abbreviations, arm order or statistical fields.

After overlap, label validity, agreement and unique source checks,
23 papers remained. One question per article. Twenty had multiple valid
annotations and three had one. No earlier EI IDs or matches to the first
60 normalized characters of earlier CT inputs. Eight positive, seven
negative, eight null direction labels. Labels and reference offsets were
not passed to Swift. Inputs and references were pinned before runtime
changes; revision 44 ran on these same papers as a baseline.

- Inputs: 93db4c711dda6e1689938fc4f4ed44499b36fe87c7ad7597ba8df33d9c6307ce
- Gold: e6f5a206c8519485d254254586e120c37b6073da687c16d7f70596cce6582ce9

### Fresh Apple and verifier-only results

| Screening group | Papers | Retrieved | Raw screen passed | Candidate on reference | Complete review, 44 to 45 | Verified |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Abbreviations | 7 | 6 | 2 | 0 | 2 to 2 | 0 |
| Multiple numbers | 8 | 8 | 1 | 1 | 1 to 2 | 0 |
| Remaining | 8 | 8 | 4 | 2 | 3 to 3 | 0 |
| Total | 23 | 22 | 7 | 3 | 6 to 7 | 0 |

Both modes matched on the same 23 papers. Raw screening and verified
comparisons were unchanged from revision 44. One missing
reference, 13 name vetoes and two quantity or unit vetoes left seven
questions with an eligible reference. Four produced no candidate there,
and three produced no verified binding. Complete review is a separate
measure: a linked review is not a raw preflight pass or an answer.
Zero verified comparisons fails the gate; precision is undefined.

PMC1693558 accounts for the additional complete review reference. Its
two definitions, whole-body vibration (WBV) and bone mineral density
(BMD), link to two mentions of the same comparison with walking. Both
mention the femoral neck at eight months. This is **one** additional
paper, not two independent observations or four independent links. The
original refusal remains in place. No statistical order or p-value was
used to manufacture an answer.

Post-run inspection of the three raw candidate cases: PMC4602159
shares one drug name across two administration routes, PMC4868921
reports separate Stroop and reverse Stroop measures with adjusted tests,
and PMC4893758 requires the comparator outside the selected fragment.
No follow-up tuning was performed on this set.

### Prior entity sample

The earlier 28-paper set retained 11 complete review references.
Structured records rose from two to four; both new records include the
full independent rationale. Manually checked against the original text:

- PMC3295238: HDL, 3.6 mg/dL, P = 0.026. Do not transfer the neighboring
  P < 0.001 or P = 0.495. Comparison context 26:1887; result 4:383.
- PMC3412848: two treatment labels, the IC expansion, both printed
  fractions and percentages, p = 0.47. Preserve the pair without
  inferring separate group estimates or a causal conclusion.
  Allocation 4:125; definition 2:0; result 46:0.

Locations are paragraph:UTF-16 offset in the pinned text, not printed
PDF pages. The independent annotations do not provide gold fields
for the individual numerical extractions.

## Regression results

- Apple plus verifier and verifier-only: 8/8 exact sourced answers,
  8/8 required abstentions, no wrong sources or errors. New controls
  cover hyphenated treatment keys, conflicting definitions, reversed
  arm order, simultaneous opposite predicates, mismatched fractions,
  ambiguous ordering, invalid probabilities, test isolation, split
  citation boundaries and clipped page ranges.
- Archived attribution replay: 3,355 passages from 232 papers passed.
  No changes on the 80-question, 451-context Apple replay. Neither
  replay is counted as fresh inference.
- Native Writer and offline WebKit passed, including citations, Zotero
  fields, structured math, custom menus, tracked edits and PDF export.
  Pinned verifier, offline assets, ARM64 executable and strict ad-hoc
  signature checks passed. Not notarized. Local candidate:
  `.build/Apple-first/Revision-45/Ryzomatic Research Pro.app`.
- The 274 earlier Apple full texts retained 2/274 correct verified
  comparisons with the original citations and 97/274 complete review
  references. No lost source links, fields, reconstructions or verdicts.
  The six reconstruction rationale checks, 22 field checks and both
  earlier cohort audits passed. Seven of nine earlier sets still fail
  for zero published comparisons.
- All 136 direct/reversed treatment pairs retained Apple decisions,
  including six consistent declines. The 94 Apple and 98 verifier-only
  measurement records across both orders kept their values and literal
  source locations. RCT-ART raw pairs stayed 19/42 and 12/25. CT raw
  pairs stayed 5/36, 2/23 and 3/10 Apple; 5/36, 2/23 and 4/10 verifier.
  CT source audits: 6/36, 5/23, 4/10 Apple and 7/36, 5/23, 5/10 verifier.
  Raw CT mismatches and held RCT-ART span 12900807 still fail. No
  reference or threshold changes.

## Reproduction

Run from desktop/macos with the pinned annotations, local assets and
archived results. Use unused tags for reruns. The two new-sample
scorers exit 1 because there are no verified comparisons. Revision 44
on the new papers was the unmodified runtime; the regression sweep
reused one temporary binary built with the Writer/compare.sh invocation
and the same offline verifier sandbox.

```sh
PAPER_SET=ei-contrasts ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-contrasts ruby Writer/ei-evidence.rb
PAPER_SET=ei-contrasts PAPER_RUN=revision45 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-contrasts PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision44-apple revision45-apple
PAPER_SET=ei-contrasts PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision44-verifier revision45-verifier
ruby Writer/order-audit.rb revision44 revision45
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

SHA-256:

- Verification.swift: d75507a12c2324085b20181d4c9aba37d6adadf608af95f2cafe9ebb8e19263f
- Research.swift: dc856ff8c223b299b58488600fd5f6891a795b17ee9fdf2a864c40ffeeaaf565
- Academic.swift (unchanged): b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
- Writer/ei-evidence.rb: f722b462aabf6bdbc96355a615140c24a008360b8504d33f8b0174389a4ab7ce
