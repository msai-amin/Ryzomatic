# Apple-first build 28: M7, revision 43

**Hold.** The new matching rules passed controls. They did not produce a
verified comparison on the fresh papers. This is an isolated Writer test
candidate, not a release. No P1 branch, model weights, confidence thresholds
or provider refusal policies were changed.

## Attribution changes

- Match reversible endpoint expressions without dropping the statistic,
  analyte, baseline reference, visit, unit or event qualifier. "Median
  time to first relapse" is not time to any relapse. A constituent of a
  composite is not an isolated endpoint.
- Distinguish intention/intent-to-treat, modified ITT, per protocol and
  other named analysis sets. A scoped result must explicitly identify the
  same analysis set. A qualifier on just one arm is insufficient. Keep
  the original question, literal source and resolved relation for scoring.
- Resolve explicit group assignments in lists of three to six named
  treatments. Require distinct labels and treatments. The result must
  identify the requested pair; a different comparator or an omnibus test
  cannot be used. Do not infer a direction from label order.
- Separately recover linked context for grouped comparisons, outcome
  lists and mixed analysis populations. Require literal anchors in one
  scoped document, reject competing matches and retain the whole
  statement. These paths have no direction and are for review only.
- Positive entailment >= 0.90 and contradiction <= 0.10. Negative
  requires local negation, contradiction >= 0.70 and entailment <= 0.30.
  Original preflight, raw/resolved checks, conflict vetoes and terminal
  provider declines remain in force.

## Previously evaluated papers

Both new records on the earlier collective/visit sample contain the full
reference and were checked against the original text. Locations are
zero-based paragraph and UTF-16 offset, not PDF page numbers.

| PMCID | Context | Result | Review only |
| --- | --- | --- | --- |
| 4990278 | 2:107 | 14:1228 | MDG and HDG jointly vs CG at one hour. No separate arm tests inferred. |
| 5702366 | 2:0 | 6:147 | Week 8 trough FEV1: ITT superiority kept distinct from PP noninferiority. No population assigned to the bracketed estimates. |

These two passages were already available to review. Structured records
rose from 2 to 4 on the 30 papers, but complete review references remained
14/30 and verified comparisons 0/30. Independent rationale labels do not
provide field-level gold for these new links.

## Fresh full texts

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations),
ev1 test excluding ev2 test. Selected 32 previously unfetched articles in
deterministic hash order before changing the runtime. Screened for
population terms, multiple treatment labels for one outcome, and endpoint
wording, in that order. Three distinct treatment strings is a proxy,
not proof of a three-arm study. Population terms may occur only in a
rationale. This is a targeted sample, not a representative prevalence
estimate.

31 papers passed the existing agreement, unique literal span, question
and text checks, with no earlier EI IDs. No sampled paper contained the
first 60 normalized characters of an earlier CT input. One question per
article. 24 had multiple valid annotations and seven had one. The 15
positive, six negative and ten null direction labels and reference spans
stayed out of the Swift runner. The 31 papers are now evaluation history,
not an untouched set for future development.

- Input SHA-256: dafedfc69fdb199142ddd6b413bc900ce05249077c3e13701f0a5b864c516bda
- Gold SHA-256: 283ef192655d39a8c55e3c77564e9caac837c9dc23767c39f7e57b5be8967edb

| Screen | Papers | Reference retrieved | Passed preflight | Candidate on reference | Complete review | Verified |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Population | 10 | 10 | 4 | 3 | 4 | 0 |
| Treatment labels | 11 | 9 | 4 | 2 | 3 | 0 |
| Endpoint | 10 | 8 | 4 | 2 | 4 | 0 |
| Total | 31 | 27 | 12 | 7 | 11 | 0 |

The live Apple result matches the revision 42 runtime. Four missing
references, eight name-only rejections, six date/quantity/unit-only
rejections and one mixed screening failure left 12. Five produced no
candidate on the reference. The seven remaining references produced no
complete binding. Complete review coverage is a separate measure, not
a stage of the verification funnel. Zero published results means precision
is undefined, not perfect.

Post-run inspection: PMC4263705 has three ordered scale estimates and a
subgroup contrast inside one intervention. PMC4497728 reports both limbs
when only one is requested. PMC4140238 names a PP analysis across visits;
the question does not specify that analysis. PMC2694359 describes risk
prediction with roles different from the generated question. Next test
independently annotated, direction-preserving group and endpoint links,
including ambiguous cases that should stay unanswered. Do not relax the
screen or tune on these 31 papers and call a rerun fresh.

## Regression checks

- Earlier Apple full texts: 2/215 verified comparisons and 73/215
  complete review references, unchanged. Per-set complete review totals
  (screen, structure, records, cohort, prospective, attribution,
  collective): 7/36, 11/39, 11/34, 11/31, 11/22, 8/23 and 14/30.
  No loss of prior citations, definition links, structured records,
  provider decisions or verdicts. Both verified directions and their
  sources were retained. Six complete reconstruction rationales, 22
  field checks and both prior cohort audits passed. Five of seven
  earlier sets still fail for zero published comparisons.
- Live verifier-only matched Apple on the fresh sample (31 questions,
  not 62 independent examples). The scorer exited 1 for both modes and
  both revisions because there were no verified comparisons.
- Apple plus verifier and verifier-only: 8/8 exact answers with source,
  8/8 required abstentions, no errors or wrong sources. New controls cover
  swapped labels, repeated group IDs, unrelated arms, omnibus findings,
  conflicting definitions, timing, unit and endpoint identity, mixed
  analysis scopes, duplicate results and clipped page ranges.
- Apple replay: 80 questions, 451 contexts, zero changes. Archived
  attribution replay: 232 papers and 3,355 passages; candidate counts,
  bindings and source order passed. Replays are not fresh inference.
- All 136 direct/reversed Apple questions retained decisions, including
  six consistent declines and no order disagreements. Across both orders,
  all 94 Apple and 98 verifier-only measurement records retained fields,
  source positions and literal spans. No new measurements.
- RCT-ART raw exact pairs stayed 19/42 and 12/25 in both modes. CT raw
  pairs stayed 5/36, 2/23, 3/10 for Apple and 5/36, 2/23, 4/10 for
  verifier-only. CT source audits were 6/36, 5/23, 4/10 for Apple and
  7/36, 5/23, 5/10 for verifier-only. Raw held RCT-ART (12900807)
  and CT mismatches still fail in both orders. No gold edits or waivers.
- Native Writer, network-disabled WebKit, staged offline asset checkpoint
  and strict ad-hoc signature verification passed. ARM64 candidate:
  `.build/Apple-first/Revision-43/Ryzomatic Research Pro.app`.
  Not notarized, no DMGs rebuilt or repository push.

## Reproduction

From desktop/macos, with the existing pinned annotations, prior evaluation
archives and local model assets. Use --files to list the required source
files. Use unused revision tags for new inference runs. The saved
revision421 scope runs used the unmodified revision 42 runtime. The
earlier collective and attribution baselines are revision421; other
earlier regression sets use revision42.

```sh
PAPER_SET=ei-scope ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-scope ruby Writer/ei-evidence.rb
PAPER_SET=ei-scope PAPER_RUN=revision43 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-scope PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision421-apple revision43-apple
PAPER_SET=ei-scope PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision421-verifier revision43-verifier
ruby Writer/order-audit.rb revision42 revision43
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

PRESERVE_EVIDENCE adds a strict comparison of prior review spans,
links, fields and anchors. The text index uses a different UUID on
each indexing pass; check local identity within each run and compare
literal locations against the pinned inputs across runs. The check
accepted the 215 prior records against themselves and detected in-memory
changes to definitions, spans and structured citations. Neither it nor
the diagnostic strata alter inference.

Runtime SHA-256:

- Verification.swift: 59649993cfd4fa5fa434c99e99b009efcbfcfe7781388fce9cb0c04f734bd324
- Research.swift: 61647c8a6d2496fa70d88b7a8dbbecf2f34418c8995fdaeff487ee8eab50a771
- Academic.swift (unchanged): b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
