# Apple-first build 28: M7, revision 47

**Hold.** Three new complete review references and eight explained
abstentions on the 11 unresolved development cases. No new verified
comparison on those cases. No verified comparisons on 17 new papers.
These results do not establish improved generalization.

## Evidence handling

- Use study-local definitions and separate statements for assignment,
  analysis population and results. Reject a proposed definition from
  hypothetical text. A subsequent explicit definition can still be
  used if there is no conflicting expansion. Preserve timed initials,
  number and unit. Never use the expansion from the question as proof.
- For paired measurements with a shared noun, match both arm descriptions
  against an explicit two-group allocation. Preserve each printed
  endpoint with its own test in source order. An additional test has
  no standing for either outcome. With two active treatments, retain a
  common test only when the author explicitly assigns it to both.
- For a ranked outcome, require the short name, design, matching group
  key and adjacent ranking to refer to the same series and count.
  A rank is not a test. Preserve literal anchors, not inferred values.
- A contradictory onset comparison can veto an answer even if the
  treatment order differs across passages. A different event or reversed
  wording with consistent direction is not a conflict.
- Unverified name gaps can add a diagnostic to the passage trace.
  Show an explanation only on an unanswered insufficient-evidence finding
  with a single unambiguous reason. No diagnostic supplies a source,
  positive vote or replacement entity. Provider declines remain terminal.
- Positive entailment >= 0.90 and contradiction <= 0.10; negative requires
  explicit local negation, contradiction >= 0.70 and entailment <= 0.30.
  Original and resolved checks, source offsets, review-only combined
  preflight, and model/calibration settings unchanged. No P1 edits.

## The 11 development cases

The local name veto remains in force in all 13 original cases. Previously
linked PMC1693558 and PMC4118506 are retained. Three further references
are now complete for review, taking this subset from 2/13 to 5/13.
Eight remain unverified and lack a complete review link. A diagnostic
does **not** count as recovered evidence.

| PMC | Disposition | Source audit |
| --- | --- | --- |
| 1713239 | Review | Correction to revision 46: the sentence starts with Borg scores but also reports FEV1. The one-second definition and three-arm allocation anchor the separate FEV1 test for both active treatments (p < 0.0001 vs. placebo). Do not borrow the first clause's two tests. |
| 4276527 | Review | Separate E2 and FA definitions, matching placebo and a 12-person crossover subset anchor storage of dietary FA. No extrapolation to the full population. |
| 5381869 | Review | Two test sessions, countermovement (CM), sham 0 vs active 1 and the adjacent seven-parameter ranking link CM displacement. No individual significance test inferred from rank. |
| 3314673 | Withhold | The Global Severity Index change does not demonstrate an effect relative to no program. |
| 3376511 | Withhold | The three groups and multiple outcome tests do not uniquely establish the requested high vs. low pair. |
| 4202567 | Withhold | Do not silently map control to sham or swap a stimulation main effect (P = 0.502) and a three-way interaction (P = 0.728). |
| 4296355 | Withhold | The 60-minute observation is not both immediate and one hour. Two- and eight-hour tests belong to different visits. |
| 4334844 | Withhold | Pre/post compliance (P = 0.760) is not a between-arm comparison. Effectiveness (P = 1.0000) is a different outcome. |
| 4663612 | Withhold | A condition test across products is not an isolated ingredient comparison. The tested blend also contains caffeine. |
| 5551190 | Withhold | Static and dynamic images have separate post hoc comparisons. No pooled image result. |
| 5771358 | Conflict | The abstract reports longer onset in the ketorolac-labelled group, while Results reports higher onset time in the lidocaine group after opening the tourniquet. The combination allocation does not resolve the opposing directions. |

On the earlier 23 papers, review coverage increased from 8 to 11. The
top three went from 6 to 8. The single verified lidocaine route contrast
and its citation were retained. The additional result in the 20-paper
route set (PMC5840469) improves an existing review: length P = 0.080,
diameter P = 0.061, not location P = 0.232 or stricture rate P = 0.024.
This is not a fourth new complete reference, nor a pooled test. Complete
review coverage in this set stayed 7/20 with zero verified comparisons.

## Fresh full texts

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations)
ev1/ev2 validation and test union. Fixed SHA-256 order
(`endpoint47:<stratum>:<PMCID>`) without prior downloads or the known
empty article. Screened seven with multiple tests, eight with compound
outcome wording, eight with capitalized names. Proxies do not imply
independent annotation of arm bindings, endpoint pairs or refusal reasons.

Seventeen articles passed the existing label agreement, unique source
offset, and overlap checks. No prior EI IDs or matching 60-character
normalized CT paragraph prefixes. One question per paper. Fourteen
had multiple valid annotations, three had one. Seven positive, four
negative, six null labels. The new inputs and gold were pinned before
changing inference. Revision 46 ran first. Labels, offsets and diagnosis
expectations were excluded from the Swift runner. No runtime tuning
after inspecting the new results.

| Stratum | Retrieved | Raw screen passed | Candidate on reference | Complete review | Verified |
| --- | ---: | ---: | ---: | ---: | ---: |
| Multiple tests | 6/6 | 3 | 2 | 3 | 0 |
| Compound outcome | 5/5 | 1 | 1 | 1 | 0 |
| Names | 6/6 | 3 | 1 | 3 | 0 |
| Total | 17/17 | 7 | 4 | 7 | 0 |

Identical totals on both revisions in Apple-assisted and verifier-only
modes. Apple: six quantity/date/unit vetoes, three name vetoes, one
unsupported negated premise, three eligible references without candidates,
four candidates without verified bindings. No provider declines. With
zero published comparisons, precision is undefined.

Post-run inspection of the four candidates:

- PMC2869037: the question encodes a nonbreaking space as HTML. The
  recurrence statement names one treatment and highlights a shorter
  interval within 48 hours. Both aliases and time windows need checking.
- PMC3701988: separate estimates for older and younger populations do
  not imply an overall absolute reduction.
- PMC5807541: a voluntary post-study crossover is distinct from the
  randomized comparison; the two percentages refer to different measures.
- PMC5966460: changes from baseline within each formulation do not by
  themselves test the between-formulation difference.

Next test: distinguish within-arm and between-arm statistics, study
phase and subgroup scope on another unexamined sample. Do not use
these 17 articles again as an independent holdout.

## Regression checks

- The 317 prior Apple full texts retained 3/317 correct comparisons with
  their original citations. Complete review coverage rose from 112/317
  to 115/317. No lost candidate spans, review links, verdicts or fields.
  Six reconstruction rationales, 22 field checks and both earlier cohort
  audits passed. Eight of eleven prior sets still fail the nonzero
  publication gate. The 17 new texts are not in these denominators.
- Apple plus verifier and network-disabled verifier only: 8/8 correct
  answers with citations and 8/8 correct abstentions in each mode.
  Checks cover prior-study attribution, inconsistent vs. equivalent
  group order, clipped pages, conflicting timed definitions, 14 unsafe
  component combinations, detached rankings and false test assignments.
  Both modes passed the 11-case development audit and the separate
  length/diameter test audit.
- Archived attribution replay: 3,355 passages, 232 papers. Apple trace
  replay: 80 questions, 451 contexts, no changes. Neither is a fresh run.
- All 136 treatment pairs, both orders: no decision changes or asymmetry,
  six consistent Apple declines. All 94 Apple and 98 verifier-only
  measurement records preserved including literal locations. RCT-ART
  raw pairs 19/42 and 12/25, CT 5/36, 2/23 and 3/10 Apple, 5/36,
  2/23 and 4/10 verifier-only. CT source pairs 6/36, 5/23 and 4/10
  Apple; 7/36, 5/23 and 5/10 verifier-only. No improvement in the
  existing CT mismatches or held RCT-ART span 12900807.
- Native Writer, offline WebKit and package checks passed, including
  citation links, Zotero fields, math, menus, tracked edits, large-document
  editing and PDF export. ARM64 executable, pinned offline verifier
  models and strict ad-hoc signature verified. Not notarized. Local
  test candidate: `.build/Apple-first/Revision-47/Ryzomatic Research Pro.app`.
  No DMG rebuild, push or release promotion.

## Reproduction

From desktop/macos with the pinned article cache, annotations, research
assets and archived results. Use an unused tag for new inference. The
revision 46 baseline used unchanged inference. The revision 47 sweep
used a temporary executable from the Writer/compare.sh compile command.
The checks for individual development cases run only after inference.
An exit status of 1 for ei-endpoints and ei-routes records the failed
nonzero-verification gate, even when the review audits pass.

```sh
PAPER_SET=ei-endpoints ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-endpoints ruby Writer/ei-evidence.rb
PAPER_SET=ei-endpoints PAPER_RUN=rerun47 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-endpoints PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision46-apple revision47-apple
PAPER_SET=ei-endpoints PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision46-verifier revision47-verifier
PAPER_SET=ei-contrasts PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision46-apple revision47-apple
PAPER_SET=ei-routes PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision46-apple revision47-apple
ruby Writer/order-audit.rb revision46 revision47
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

SHA-256:

- Fresh inputs: e62e8624b00d7e904ecda04c43cd1c1d92537d1cd6682f41570055154ebcbf48
- Fresh references: 290081b82ee2b28c84d214cf0ed3891f527d27133aa956f3f0f5c665ff2830a9
- Verification.swift: 85088be6277f3bce3a3d4fd56574709cb8c39f8526c940663bddecabb49f4554
- Research.swift: 9acd697c93fedb0ce2de9b1a6d64688033c3ff207a67536e925c0b5a7d59e376
- Academic.swift (unchanged): b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
- Writer/ei-evidence.rb: df7f034dd7ee818a1e2dab697ba0750e77ccba97f63ed88e80f5d32f564417bd
