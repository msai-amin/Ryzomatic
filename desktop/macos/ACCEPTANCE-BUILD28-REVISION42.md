# Apple-first build 28: M7, revision 42

**Hold.** Better review coverage is not a verified comparison. No
change to P1, the model assets, the Apple refusal policy, or the
independent research engines. No release promotion.

## Evidence attribution

- Verification.swift: link a collective observation to literal allocation
  evidence within the same book, source digest and page scope. Check for
  rival assignments, additional arms, crossover and factorial designs.
  A shared final noun can corroborate a separately named pair; it cannot
  supply an absent treatment. Keep the full allocation visible.
- Keep one shared outcome as one field. For text explicitly listing
  identical rates, require two distinct drug or regimen labels and equal
  in-range printed percentages. Never attribute a regimen to just one of
  its components. Neither shared values nor similar rates prove a null.
- For supported between-group comparisons, require the requested visit,
  relation and endpoint. Match up to six unique visit/test pairs. Keep
  each OR, RR, HR or MD with its printed 95% interval and p-value. Reject
  duplicate visits, mixed effect types, invalid bounds, out-of-range
  probabilities and conflicting reports instead of choosing the first.
  Preserve the source sentence and Methods citation. These are
  review-only fields, not a basis for a polarity or confidence score.
- A timed null claim with an explicit named pair and compatible reported
  test may reach the existing verifier. Route both "did not differ
  significantly" and "did not significantly differ" through the null
  consistency check. Never derive significance from a test alone.
- Original gates retained: positive entailment >= 0.90 and contradiction
  <= 0.10; negative explicit local negation, contradiction >= 0.70 and
  entailment <= 0.30. Original preflight and conflict vetoes still apply.
  A provider decline is terminal.
- Writer/ei-evidence.rb independently checks that collective field
  values occur in the Results anchor, not merely somewhere in the paper.
  It also reports retrieval, screening, candidates and review coverage
  by target group. No annotations were passed to the Swift runner.

## Development audit

Three additional collective review records were checked against the
prior papers. Indices are paragraph indices in the pinned text, not
printed PDF pages.

| PMCID | New review evidence | Source indices |
| --- | --- | --- |
| 1851720 | Allocation and the reported comparison between the two arms | 11, 70 |
| 2699720 | One shared 3.4% reduction at one year, not two estimates | 13, 20, 109 |
| 3718642 | Both named regimens, each explicitly at 11.5% at month 12 | 5, 202 |

These fields were checked against the source. The independent labels
supply direction and rationale, not field-level numeric gold. The
multi-visit effect/interval parser was exercised with controlled cases;
do not infer independent validation of every grammar from these records.

## Fresh sample

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations)
ev1 test, excluding ev2 test and previously fetched articles. Before
runtime changes select 16 articles containing collective terms in the
annotated rationale and 16 more with visit language in the outcome and
rationale. Use deterministic PMCID hash order, not direction or model
performance. Require unique exact reference location, valid agreeing
labels, no earlier EI IDs, and the existing question and text exclusions.
15 papers per group survived. 27 had multiple valid annotations and
three had one. No earlier CT sentence's first 60 normalized characters
were found in these texts. This is a targeted test, not a random
sample of all papers.

- Inputs: 779345060e5abfb78db7c653890877088f213786282951fe25b252cd204626a8
- Gold: 8bf64537e00dd93ac426c2ff9fa3eef34b60135252867786fb0131390c9b7cf8

| Target | Papers | Retrieved | Screened | Candidates on reference | Complete review spans | Verified |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Collective | 15 | 15 | 9 | 2 | 7 | 0 |
| Visit | 15 | 15 | 8 | 5 | 7 | 0 |

Both Apple and verifier-only match the prior runtime. The seven candidate references
included a composite endpoint vs a single component (2755037), a
misspelled endpoint with an analysis-population qualifier (2858204),
a list of findings without an isolated estimate (3539107), a
before/after qualifier (3778569), two active arms (4990278),
noninferiority and superiority in different analysis populations
(5702366) and a genotype subgroup with a survival endpoint (5835896).
These are post-run observations, not changes to the gold data. None
cleared the binding stage. No verified outputs means precision is
undefined, not 100%. The new scoring runs exit 1. Reserve different
documents for any subsequent transfer claim.

## Regression results

- 185 earlier Apple full texts: complete review references 57 to 59.
  EI prospective went from 10/22 to 11/22 and EI attribution from
  7/23 to 8/23. The other four sets retained 7/36, 11/39, 11/34
  and 11/31. No losses of prior citations, definition links,
  reconstructions, provider decisions or binary verdicts. Both verified
  comparisons (PMC2409349 and PMC5799986) retained their direction
  and literal sources; 2/185 before and after. The four zero-publication
  sets still fail. Six reconstruction rationales, 22 fields and both
  earlier cohort audits passed.
- All 136 direct and reversed treatment questions retained Apple
  provider decisions, six consistent declines, no disagreements.
  All 94 Apple and 98 verifier-only measurement records across both
  orders retained their fields and literal locations. RCT-ART raw pairs
  remain 19/42 and 12/25. CT raw pairs remain 5/36, 2/23, 3/10 Apple
  and 5/36, 2/23, 4/10 verifier. CT source audit: 6/36, 5/23, 4/10
  Apple and 7/36, 5/23, 5/10 verifier. Existing exponent span and
  missing annotation signs still fail the raw held RCT-ART and CT tests.
- Apple and verifier controls: 8/8 exact sourced answers, 8/8 required
  abstentions. The new cases cover shared and equal values, visit-specific
  tests, scopes, 23 unsafe joins, persistence, provider vetoes and two
  negative word orders with conflicting p-values. Existing 275 attribution
  checks passed. No changes on the 80-question, 451-context Apple replay.
  Archived attribution checked 3,355 passages in 232 articles; it was not
  fresh inference.
- Build 28 ARM64 test candidate: .build/Apple-first/Revision-42/Ryzomatic Research Pro.app.
  Native Writer suite, network-disabled WebKit checks, pinned offline
  assets and strict ad-hoc signature passed. Not notarized. No release
  DMGs or push.

## Reproduction

Use desktop/macos with revision 41's inputs. Obtain the files listed
by --files from the pinned annotations/txt_files directory with the
ei- filename prefix in Writer/evaluation. Use new output tags for
reruns. The scoring commands refer to the stored runs.

```sh
PAPER_SET=ei-collective ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-collective ruby Writer/ei-evidence.rb
PAPER_SET=ei-collective PAPER_RUN=revision421 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-collective ruby Writer/ei-evidence.rb revision41-apple revision421-apple
PAPER_SET=ei-collective ruby Writer/ei-evidence.rb revision41-verifier revision421-verifier
PAPER_SET=ei-attribution ruby Writer/ei-evidence.rb revision41-apple revision421-apple
ruby Writer/order-audit.rb revision41 revision42
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

Earlier sets and replays used revision42 during the regression sweep.
The final negative-word-order correction was made during that sweep,
before inspecting fresh scores. The app, both control paths, the
30-paper Apple and verifier runs and the earlier 23-paper Apple set
were rebuilt or rerun with the correction (revision421). Other earlier
sets were not all rerun after this correction. Repeated runs on the
same papers are not additional holdouts.

Verification.swift SHA-256:
21e61f0ee4fc4b4127a72c1b69b96a32edc7b15dc988ef98d333ec254d20f51f.
Academic.swift unchanged:
b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d.
