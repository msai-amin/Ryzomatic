# Apple-first build 28: M7, revision 48

**Hold.** This revision improves attribution and the inspection of
evidence. It did not improve verified yield on the fresh sample. Do
not count a structured review, diagnostic, or abstention as a verified
answer. Work is confined to the separate Writer checkout. No P1 or
model changes.

## Scope of a comparison

- Match a population or study-phase prefix to the requested outcome.
  Do not drop a population, substitute a different study phase, or use a
  result detached from a scope declaration as an unqualified comparison.
- Bind signed changes to their named arms, checking both orders. Within-arm
  tests cannot establish the between-arm result. Require a separately
  printed between-group finding, compatible direction and test. Do not
  infer significance from two p-values, magnitudes or overlapping intervals.
- Store study scope as an optional, source-linked review record alongside
  prior evidence. Its anchors must be literal excerpts with a common book
  and digest, within the requested page range. A unique record requires
  individual and combined preflight. Existing local name/quantity
  exceptions are review-only. Study records do not enter the voting pool.
- Keep the original source and claim for raw and resolved checks.
  Positive entailment >= 0.90 and contradiction <= 0.10; negative requires
  explicit local negation, contradiction >= 0.70 and entailment <= 0.30.
  No confidence boost, calibration change, provider override, relaxed
  reference, or change to the nonzero-publication gate.

## Earlier development cases

The following are post-run field checks on earlier papers, not fresh
performance claims. In both modes all four records contained the full
annotated reference and passed 20 field checks. The four records add
14 anchors, with each highlight checked against the original UTF-16
source offset. Complete review coverage on this 17-paper set is still
7/17, and neither revision published a verified comparison.

| PMC | Attributed result | Limit |
| --- | --- | --- |
| 3701988 | Absolute reduction 16.5% (p < 0.0001) in the elderly and 8.5% (p = 0.016) in younger patients. | Not an overall estimate or an interaction test. Relative reductions are separate. |
| 5966460 | Within-subject protein-expression changes at 2 hours: 76/382 (19.9%) and 36/382 (9.4%), each with its own reported test. | These are changes from the averaged baseline, not a test comparing the two formulations. The passage was present before, but its full reference is now precisely highlighted. |
| 5807541 | Fatigue-disrupted quality of life: randomized estimate 39% (P = 0.002); voluntary follow-up 35% over 21 days. | Do not swap in the neighboring severity measures or transfer the randomized p-value to the elective follow-up. The independent reference covers the latter. |
| 2869037 | Time to recurrence within 48 hours, highlighting 4 to 16 hours. Preserve the printed arm key and test. | No transfer of significance to the full 48 hours, and no use of the adjacent recurrence-rate comparison. |

## Fresh benchmark

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations),
ev1/ev2 validation and test union, previously unfetched articles. Fixed
SHA-256 order (`phase48:<stratum>:<PMCID>`). Six phase, four population,
eight change/comparison and six remaining articles selected before
inference. Vocabulary screens are sampling proxies, not independent
annotations of every statistical field or refusal reason.

Twenty articles passed existing label-agreement, overlap and unique
source-span rules. Nineteen had multiple valid annotations; one had
one. Eight positive, five negative, seven null direction labels. One
question per paper. No prior EI ID or matching normalized 60-character
CT paragraph prefix. The runtime received the document and question
only. Inputs and annotations were separately pinned, and runtime
changes were frozen before inspecting new outcomes.

| Sampling stratum | Papers | Reference retrieved | Raw screen passed | Reference candidate | Complete review | Verified |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Phase | 5 | 5 | 1 | 1 | 1 | 0 |
| Population | 3 | 3 | 2 | 1 | 2 | 0 |
| Change/comparison | 7 | 6 | 5 | 0 | 2 | 0 |
| Other | 5 | 5 | 1 | 1 | 1 | 0 |
| Total | 20 | 19 | 9 | 3 | 6 | 0 |

Same totals for revisions 47 and 48, both Apple-assisted and verifier
only. No new study record on this sample. No provider declines. With
zero verified comparisons precision is undefined. Of 20 Apple references,
one was missing; seven failed quantity/date/unit checks, one name, one
negation and one attribution check. Six eligible references had no
candidate. Three candidates did not verify.

- PMC2852703: explicit percentage ordering, but the p-value is inside
  the second group's parentheses. Do not convert numerical ordering
  into an explicit statement of significance.
- PMC3664320: a Japanese subgroup, separate survival intervals and
  a stratified one-sided hazard-ratio test. The question does not
  restrict its population. The test must not be assigned to the medians.
- PMC5801518: a compound intervention description and participant
  perception result. Treatment identities were not verified.
- PMC5769191: the requested comparison uses a long intervention and
  visit schedule. Retrieval missed the reference using generic arm names.

Priority for another untouched sample: retrieval from allocation to
generic arm labels, outcome-specific interval/test ownership, and
population-aware handling of subgroup results without pooling.

## Regression checks

- Revision 47 vs. 48, 334 earlier Apple full texts: 3/334 verified
  comparisons with unchanged citations and 122/334 complete review
  references in both runs. No lost candidate spans, prior review links,
  structured fields, binary verdicts or provider decisions. Nine of the
  12 earlier sets still fail the nonzero-publication gate. Six rationale
  and 22 field checks, both cohort audits and the 80-question, 451-context
  Apple replay passed. The 20 new articles are excluded from this total.
- No asymmetry or decision changes in 136 treatment pairs, including six
  consistent Apple declines. Across both orders all 94 Apple and 98
  verifier-only measurements retained their values and source locations.
  RCT-ART raw pairs remain 19/42 and 12/25. CT raw pairs remain 5/36,
  2/23, 3/10 Apple and 5/36, 2/23, 4/10 verifier. CT source pairs remain
  6/36, 5/23, 4/10 Apple and 7/36, 5/23, 5/10 verifier. Existing CT
  mismatches and held RCT-ART span 12900807 still fail.
- Native ARM64 build, offline Writer and WebKit tests passed, including
  signed values, citations, Zotero fields, custom menus, math, tracked
  changes, large documents and PDF export. Pinned offline verifier models,
  ARM64 executable and strict ad-hoc signature verified. Local candidate:
  `.build/Apple-first/Revision-48/Ryzomatic Research Pro.app`.
  No notarization, release promotion, DMG creation or push.
- Both modes: the original 8/8 sourced answers and 8/8 required
  abstentions passed, with zero wrong sources or errors. The new controls
  checked 20 exclusions, 17 unsafe links and four saved review records.
  In the separate synthetic inference challenge, 4/5 positive or null
  comparisons verified with exact source, and 9/9 mismatches abstained.
  The unverified null statement failed the model threshold. Do not count
  it as a successful answer. The challenge uses the verifier directly
  within each control run, not independent model predictions.
- Prior named-entity decisions, scoped endpoint values, and review-only
  controls passed. Archived attribution replay: 3,355 passages from 232
  papers, no replay failure. Archived passages are not fresh inference.

## Reproduction

Run from desktop/macos with the pinned paper files, offline research
resources and prior evaluation outputs. Use new run tags for new inference.
Both revision 47 baseline processes logged 20/20 completed papers before
the outer shell reported a trailing syntax error after its on-disk
compile list was edited during execution. Both JSON files were validated
for expected IDs, positions, quoted text and completeness. Subsequent
script syntax checks and both full control runs exited successfully.
The new paper sweep used one temporary binary compiled with the same
source list and flags as Writer/compare.sh. A scorer exit of 1 on a set
without a verified comparison is a failed acceptance gate, not a passing
test even when the separate attribution audit succeeds.

```sh
PAPER_SET=ei-phase ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-phase ruby Writer/ei-evidence.rb
PAPER_SET=ei-phase PAPER_RUN=repeat48 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-phase PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision47-apple revision48-apple
PAPER_SET=ei-phase PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision47-verifier revision48-verifier
PAPER_SET=ei-endpoints PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision47-apple revision48-apple
PAPER_SET=ei-endpoints PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision47-verifier revision48-verifier
ruby Writer/order-audit.rb revision47 revision48
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

SHA-256:

- Fresh inputs: d64e9c3250f88aaf85c531b3ee9e8f1c86196ebc58908038df990929c161692a
- Fresh annotations: 2b93671b1385cd4a3f06a597dd68671166011c8f84591ba1865d4bc7307dde26
- StudyScope.swift: 5f3c54fdfd90720cb302cee3b78398b5da703f913bea0cbbce13c75c9eb06886
- Verification.swift: 1690c92a1ec64e1876b3b84baaac9742aeb64418b7f81ad134c359c383ea0ba4
- Research.swift: ee354859bd52692f59f1590d6e93d78b2ca2c02a701261e97d726298fcbd032d
- Academic.swift (unchanged): b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
- Writer/ei-evidence.rb: 6e83ad46ac0d0d2cf523fc94dab81dd5478bac6242c485471c8058e09a081fff
