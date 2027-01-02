# Apple-first build 28: M7, revision 46

**Hold.** One additional verified comparison on the 23-paper development
set, one additional complete reference for review and one more specific
test attribution. No verified comparisons on 20 new papers. Do not use
the development gain as a generalization estimate. Local Writer test
candidate only. No P1 changes, release promotion, push or DMG rebuild.

## What changed

- For a shared drug, require two distinct administration routes, the
  identical treatment name and endpoint, explicit frequency language,
  two ordered percentages in range and a compatible significance test.
  Preserve order when the question is reversed. No dose, formulation,
  treatment-class or other-agent substitutions. This is a narrow
  same-agent comparison, not a claim of causation.
- Keep each observation and its comparison test together. Use a printed
  allocation key before interpreting a nested list of group means.
  Match the entire test name, not a suffix. For two timed results, require
  the allocation and preparation to agree, four valid median/IQR pairs,
  both named periods and the printed ordering of the two tests.
- Additional review paths cover a base drug plus an adjunct and a
  crossover with separately defined drug and endpoint aliases. These
  pass synthetic controls, but neither recovered its target paper.
- Context may yield review material only. A missing local name or quantity
  still requires combined preflight on literal anchors in the same scope;
  other vetoes are terminal. No change to the research engines, thresholds,
  conflict rules or provider-decline handling. Positive entailment >= 0.90
  and contradiction <= 0.10; negative requires explicit local negation,
  contradiction >= 0.70 and entailment <= 0.30. Check both raw and
  resolved text. No answer inferred from a nonsignificant test.

## Development audit

On `ei-contrasts`, 22/23 references retrieved, seven passed raw screening
and three generated candidates there, all unchanged. Both modes went
from 0 to 1 correct, cited comparison and 7 to 8 complete review spans.
No other comparison was published. The additional verification was
**not** one of the 13 name vetoes. A verified comparison is not a binary
causal verdict.

- PMC4602159: cough was more frequent with topical than intravenous
  lidocaine (46% vs. 26%; P = 0.004). Both routes, the shared drug and the
  endpoint occur in one exact citation. Raw entailment 0.9771 and
  contradiction 0.0229; resolved 0.9893 and 0.0107, respectively.
- PMC4868921: reverse Stroop is LT 3.22 vs. WL 1.59, adjusted p = 0.015;
  ordinary Stroop is 3.88 vs. 1.22, adjusted p = 0.013. Only the first
  pair is attributed to reverse Stroop. This improves a review already
  present, not a new answer. PMC4893758 remains unbound: the selected
  fragment lacks its comparator.

### All 13 name vetoes

Raw local vetoes stayed at 13. Complete reference coverage for these
cases increased from 1/13 to 2/13 via linked evidence, leaving 11
unresolved. No new verdict or comparison from a veto. This is an audit
of the passages against the questions, not a relabeling of the dataset.

| PMC | Outcome and reason |
| --- | --- |
| 1693558 | Retained review. WBV and BMD definitions connect to walking and femoral neck density at eight months. |
| 1713239 | The selected result measures Borg score, not the requested FEV1. Do not substitute outcomes. |
| 3314673 | A decrease within the program is not an explicit comparison with no program. |
| 3376511 | Three arms and multiple tests. "Less" user control does not uniquely identify the requested low arm. |
| 4118506 | New review. Random allocation and syringe preparation confirm the fentanyl dose and the 0.9% saline placebo. After LAI P = 0.009; immediate postprocedure P = 0.001. No pooled effect. |
| 4202567 | Do not map control to sham without proof. Stimulation main effect P = 0.502 is distinct from the interaction P = 0.728. |
| 4276527 | Unresolved. The E2 crossover is a subset. No complete link from the two definitions through the subset to dietary FA storage was returned. |
| 4296355 | A 60-minute observation does not establish the joint immediate and one-hour request. Do not use two- or eight-hour tests. |
| 4334844 | Pre/post compliance is not a comparison with usual care, nor the separate effectiveness test. |
| 4663612 | A multi-ingredient product containing caffeine is not isolated theacrine. |
| 5381869 | A ranking of multiple changes does not isolate anodal vs. sham displacement. |
| 5551190 | Distinct dynamic and static conditions cannot be pooled as one nature-image comparator. |
| 5771358 | Unresolved. The allocation supports a combination, but broad conflict checks also encounter "ketorolac only" and other studies with three groups. Do not treat the shortened label as monotherapy. |

## New full texts

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations),
union of ev1 and ev2 validation and test. Fixed SHA-256 order
(`route46:<stratum>:<PMCID>`), excluding previously downloaded papers and
the known empty text. Four remaining route-vocabulary articles, ten with
multiple tests, ten with capitalized names. The strata are screening
proxies, not independent annotations of arm order, aliases or p-values.

Twenty of the 24 passed the existing selection, agreement, overlap and
unique source-span checks. One question per paper. Fifteen had multiple
valid annotations, five had one. Five positive, six negative and nine
null direction labels. No previously used EI article ID or match to the
first 60 normalized characters of previous CT inputs. Inputs and reference
hashes were pinned before runtime changes. Revision 45 ran on the same
sample first. No gold labels or reference offsets passed to Swift. No
runtime changes after examining the new results.

| Stratum | Papers | Retrieved | Screen passed | Candidate on reference | Complete review | Verified |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Route terms | 3 | 3 | 2 | 0 | 2 | 0 |
| Multiple tests | 9 | 9 | 8 | 1 | 5 | 0 |
| Names | 8 | 8 | 1 | 0 | 0 | 0 |
| Total | 20 | 20 | 11 | 1 | 7 | 0 |

Both revisions and both modes had the same totals. Apple: five name
vetoes, three date/quantity/unit vetoes, one provider decline, ten
screened references without candidates and one unresolved candidate.
Verifier-only: the decline (PMC5735483) was a quantity/unit veto instead.
Zero publications means precision is undefined. The fresh gate fails.

PMC5569261 changes both route and dose (80 vs. 40 mg), so it cannot test
an unqualified same-dose route contrast. PMC5840469 was the sole raw
reference candidate: length (P = 0.080) and diameter (P = 0.061) have
separate tests and a composite treatment label. There is no pooled test.
Next priority: bind full arm descriptions to study-local short names,
separate current allocation from cited studies, and decompose multiple
endpoints before statistical attribution. Validate on another untouched
sample, including route contrasts at the same dose.

## Regression results

- Both Apple plus verifier and network-denied verifier only: 8/8 exact
  with source, 8/8 correct abstentions, no errors or wrong sources.
  New controls include route reversal, 14 invalid route statements, four
  review-only cases with page clipping, and 15 unsafe associations.
  Post-run development checks passed in both modes for route order,
  both timepoints, both means, and the endpoint-specific adjusted test.
- Earlier 297 Apple full texts: 2 to 3 verified comparisons with correct
  direction and exact citations, 104 to 105 complete review references.
  No loss of prior verified sources, candidate spans, linked evidence,
  structured fields or binary decisions. Six reconstruction rationales,
  22 field checks and both cohort audits passed. Seven of ten earlier
  sets still fail the nonzero-publication gate.
- Archived attribution: 3,355 passages / 232 papers passed. Apple trace
  replay: 80 questions / 451 contexts, no changes. Not fresh inference.
- All 136 direct/reversed treatment pairs retained decisions, including
  six consistent Apple declines. No asymmetries. Across both orders,
  the 94 Apple and 98 verifier-only measurement records retained their
  values and literal locations. RCT-ART raw pairs unchanged at 19/42
  and 12/25. CT raw pairs unchanged at 5/36, 2/23 and 3/10 Apple;
  5/36, 2/23 and 4/10 verifier. CT source audits: 6/36, 5/23, 4/10
  Apple and 7/36, 5/23, 5/10 verifier. Existing CT mismatches and held
  RCT-ART span 12900807 still fail. No changes to references or gates.
- Native Writer and offline WebKit passed, including editing, Zotero
  fields, citations, math, custom menus, tracked revisions and PDF
  export. Pinned offline assets, ARM64 binary and strict ad-hoc signature
  verified. Local test candidate only, not notarized:
  `.build/Apple-first/Revision-46/Ryzomatic Research Pro.app`.

## Reproduction

Run from desktop/macos with the local pinned annotations and archived
results. Use an unused tag for new inference. Revision 45 is the
pre-change runtime on the same fresh papers. The sweep used a single
temporary binary compiled as in Writer/compare.sh, the existing offline
assets and network denial for verifier-only runs. Development audit
assertions are post-run only. The two fresh scorers exit 1 because
neither revision produces verified comparisons there.

```sh
PAPER_SET=ei-routes ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-routes ruby Writer/ei-evidence.rb
PAPER_SET=ei-routes PAPER_RUN=rerun46 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-routes PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision45-apple revision46-apple
PAPER_SET=ei-routes PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision45-verifier revision46-verifier
PAPER_SET=ei-contrasts AUDIT_TREATMENT=1 ruby Writer/ei-evidence.rb revision46-apple revision46-verifier
ruby Writer/order-audit.rb revision45 revision46
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

SHA-256:

- Fresh inputs: c97ce95667de8d05b3e2539e221258b633e3db0e926e540e7238075309fb2da4
- Fresh references: a88dcb76f77b201fa71a219c891f3e76f4251e9b9f5c0ae3e9690fdaaf22c60c
- Verification.swift: b414413b1be1b9d9691e5f3eae535dc994306c0f2daf7cf070872182a7c19495
- Research.swift: 55f09d1b45a9e3446c9172b8610dd1e530ce84a8087f6f30d9db970688f66328
- Academic.swift (unchanged): b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
- Writer/ei-evidence.rb: c802b0f4d4a37851eb2e631d77eba6393b9b8263a9a074279abbb859a7357cc3
