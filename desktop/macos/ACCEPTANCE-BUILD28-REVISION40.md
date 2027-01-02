# Apple-first build 28: M7, revision 40

**Hold.** Gains on previously tested material did not transfer to the
new full-text sample. No P1 changes, research-engine changes, release
DMGs or release promotion. A comparison is not a causal yes/no answer.

## What changed

- Verification.swift: align two to six observations per arm by identical
  ordered visit sequences. Require unique visit labels, a common start
  at baseline and matched scales and uncertainty types. A final visit
  needs an endpoint label. Also recognize a narrowly specified pair of
  from/to sequences with explicit "respectively", a follow-up interval
  and both named treatments. Check the reported trend and keep the
  starting values in source order. Never infer a missing change.
- Bind a named population to its own clause. Require the same explicit
  subgroup in the question and source, both treatments within the
  clause, one unambiguous match and a recoverable sentence anchor.
  Do not extrapolate the subgroup to all patients.
- Keep absolute changes, relative changes, reductions and final levels
  separate. Do not identify percentages with percentage points. Keep a
  printed absolute/percent pair together, check signs, repeated group
  concentration and ordering of larger/smaller reductions. Do not
  calculate a percentage or accept an unlabeled percent as an explicitly
  requested relative change. These records are for review only.
- Recognize additional explicit significant and null comparisons,
  including two measurement methods. An inline statistical test cannot
  provide the missing assertion. A comparison still requires the original
  source and the resolved relation to clear their respective checks.
  Thresholds unchanged: entailment >= 0.90 and contradiction <= 0.10;
  for negative evidence, explicit local negation, contradiction >= 0.70
  and entailment <= 0.30. No fallback after an Apple refusal.

## Full texts

The new set uses [Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations)
at a pinned revision. Before runtime changes, select the first 26
previously unfetched eligible ev2 test IDs in hash order. Require a
unique exact rationale at the annotated offset, no conflicting valid
direction codes, no prior EI paper ID, and the existing normalized
question and passage exclusions. Freeze inputs and labels separately.
22 papers survived: 18 questions with two valid annotations, four with
one. Eight positive, nine null and five negative direction labels. No
shared 60-character normalized CT sentence prefix was found in the 22
texts. This is a broad full-text test, not an independent gold standard
for every new subgroup or longitudinal field.

| Apple sample | Complete references available for review | Verified comparisons |
| --- | ---: | ---: |
| EI screen | 7/36 | 0 |
| EI structure | 11/39 | 1 |
| EI records | 11/34 | 0 |
| EI cohort | 11/31 | 0 |
| EI prospective | 10/22 | 0 |

The one recovery on the earlier 140 papers was PMC2409349. The cited
null comparison used the same paragraph (index 16), offset 4993 and
literal span previously shown as a reported contrast. No causal verdict.
A first pass (revision40) hid seven supplemental review suggestions on
promotion. The post-verification merge was corrected in revision401.
The final Apple run restored all ten suggestions with the earlier
locations, offsets and quotes intact. The raw and resolved contradiction
scores were 0.732 and 0.837. The structure scorer alone exits 0.
The six earlier reconstruction rationales, 22 fields and both cohort
audits passed. Zero publications is a failing score, not evidence of
perfect precision.

Both paths retrieved all 22 fresh rationales. 14 survived screening,
five produced at least one candidate on the reference passage and
none bound. Neither a provider decline nor a threshold failure explains
these missing bindings. No fresh verified gain over revision391.
All five candidate papers had unresolved contrasts:

| PMCID | Next attribution check, not a new answer |
| --- | --- |
| 2596788 | Education arm and scores at multiple visits |
| 2699714 | C-peptide vs percent change in area under the curve |
| 3687883 | Multiple treatments and time windows |
| 5633094 | Between-arm weaning time vs within-arm pressure |
| 5799986 | Treatment and endpoint paraphrases |

These 22 are now development data. Use new paper IDs for the next
transfer claim. Do not promote references solely on overlap.

## Regression results

Review pairs on supplied real result sentences, not full-text QA.
Both arm orders gave the same totals. Source audit preserves minus
signs omitted by some curated point spans.

| Set | Apple raw | Verifier raw | Apple source | Verifier source |
| --- | ---: | ---: | ---: | ---: |
| RCT-ART | 19/42 | 19/42 | not rescored | not rescored |
| RCT-ART held | 12/25 | 12/25 | not rescored | not rescored |
| CT diabetes | 5/36 | 5/36 | 6/36 | 7/36 |
| CT diabetes held | 2/23 | 2/23 | 5/23 | 5/23 |
| CT glaucoma | 3/10 | 4/10 | 4/10 | 5/10 |

- CT glaucoma source matches rose from 1 to 4 for Apple and 2 to 5
  for verifier-only. New pairs: 15857284 (two trajectories), 1882923
  (pressure decreases with percentages) and 8145982 (signed changes).
  The last prints -8.4 and -3.1, while annotations give 8.4 and 3.1.
  The raw CT tests still exit 1. The RCT-ART held test also exits 1
  for the existing square-exponent span mismatch on 12900807.
- Across 136 direct questions and their reversals, no prior record,
  source location, quote, phase or provider decision changed. Direct
  review records: Apple 44 to 47, verifier 46 to 49. These counts include
  attempts, not just exact matches. Six consistent Apple declines;
  zero order disagreements or outputs following decline.
- Both control paths passed 14 new follow-ups in both orders, 35 unsafe
  cases, 47 comparison cases, the earlier 275 attribution checks,
  8/8 sourced answers and 8/8 required refusals. The archived replay
  passed on 3,355 passages in 232 papers (not fresh inference). The
  80-question Apple window replay retained decisions on 451 contexts.
- Native Writer and network-disabled WebKit checks passed. Final local
  ARM64 test app: .build/Apple-first/Revision-40.1/Ryzomatic Research Pro.app.
  Strict ad-hoc signature and pinned offline assets verified. Not notarized.

## Reproduction

From desktop/macos use revision 39's evaluation assets, original inputs
and pinned EI metadata. Put the files listed by --files from the pinned
annotations/txt_files tree in Writer/evaluation with the ei- prefix.
Use unused run tags when rerunning; the commands below identify the
recorded artifacts. revision391 is the previous Apple baseline (also
run verifier-only for the new sample); revision39 is the earlier
verifier baseline on paired sets.

```sh
PAPER_SET=ei-prospective ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-prospective ruby Writer/ei-evidence.rb
PAPER_SET=ei-prospective PAPER_RUN=revision401 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-prospective ruby Writer/ei-evidence.rb revision401-apple revision401-verifier
PAPER_SET=ei-structure PAPER_RUN=revision401 bash Writer/compare.sh papers apple
PAPER_SET=ei-structure AUDIT_COHORT=1 ruby Writer/ei-evidence.rb revision401-apple
ruby Writer/order-audit.rb revision391 revision40
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

For the other full texts, both orders of the five measurement sets,
structure-replay and window-second, use revision 39's commands with
the revision40 run tag. The post-verification change only affects
reported comparisons without causal verdicts. After that change the
affected structure set and the fresh set were rerun as revision401,
along with both control suites and the Writer build tests. No other
full-text set or paired measurement produced a comparison. The second
fresh run checks reproducibility on the same 22, not a second holdout.

Final SHA-256:
- Verification.swift: 85a520df41a4b76cc676832aebafcf8aa184d973634be66cd2b9f4beb92c4961
- Academic.swift: b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
- Writer/ei-evidence.rb: 58fd8be75fea5c63814ee11aea92795d3fb132397ccec270c4b6651b956fa7bf
