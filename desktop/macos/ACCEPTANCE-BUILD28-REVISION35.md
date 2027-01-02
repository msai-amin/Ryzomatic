# Apple-first build 28: M7, revision 35

**Release gate: not passed.** Exact two-arm measurement extraction on
the new sentence benchmark improved from 0/42 to 3/42 (7.1%). All six
emitted arm values matched the external annotations. This is a small
review-only gain, not an accuracy or precision claim about academic
answers. The earlier 140 full-text questions still produced no verified
comparisons. P1 and packaged model assets were not changed.

## What changed

- Verification.swift: source-backed arm spellings from the existing
  ambiguity-checked glossary, and a narrow set of endpoint alternatives
  including use of X / X use, rates and duration phrases. Endpoint
  matching retains visit and unit constraints. No fuzzy fallback for a
  missing comparator or dose. The classification inputs remain the
  original evidence and independently checked claim.
- TrialStatistics identifies disjoint literal mentions of both arms and
  the endpoint. It links values through explicit local labels or a
  paired list with "respectively". Counts with percentages, signed
  values, dispersion and some confidence intervals remain together.
  Conflicting records are withheld. A single trailing p-value is
  displayed as reported, never used to infer a direction.
- The review path runs after abstention. It retains literal anchors,
  checks the original passages and joint evidence and does not add votes,
  confidence or answer sources. Records are persisted and navigable in
  Research Views. Original refusal, conflict and citation gates remain.
  No entailment thresholds changed: positive >= 0.90 with contradiction
  <= 0.10; negative contradiction >= 0.70 with entailment <= 0.30
  and explicit local negation.
- The matcher is conservative and limited to a single result sentence,
  not a general scientific relation model. It does not resolve every
  abbreviation, shared unit, multi-endpoint list or nested interval.

## Independent benchmark

Source: [RCT-ART gold corpus](https://github.com/jetsunwhitton/RCT-ART/tree/b927d688778e82b49429e707bf02da42eb59f9d1/datasets/3_gold_corpus/domains).
The [dataset description](https://github.com/jetsunwhitton/RCT-ART/tree/b927d688778e82b49429e707bf02da42eb59f9d1)
defines links from interventions and outcomes to measurements. These
are external annotations, not new adjudications of generated questions,
causal claims, paraphrases or yes/no answers.

Writer/rct-art.rb pins the six domain files, filters accepted records
with a PMID, two treatment entities, one outcome, two numerical measures
and complete matching relation edges. Excludes known matching identifiers
and previously indexed normalized text prefixes/suffixes. This text
check is not an exhaustive PMID-to-PMCID linkage audit. Select one
sentence per PMID, using a fixed digest order. 67 articles eligible;
42 held out for this test, 25 unused. Input and annotation hashes were
frozen before runtime changes. The questions use the annotated treatment
and outcome names, with arm order varied deterministically. Swift
receives only the question, identifier and source sentence; never the
value labels, relation edges or reference positions.

A pair counts only if both labels and measured values and the outcome
match the external spans after case, whitespace and minus normalization.
The scorer also checks the cited document, offsets, uniqueness, literal
source text and absence of an answer from review records. This measures
attribution given known entity names, not end-to-end document retrieval.
All 42 source sentences were present in primary retrieval.

| Run | Exact pairs / 42 | Exact arm values emitted | Provider declines |
| --- | ---: | ---: | ---: |
| Revision 34 Apple | 0 | 0 | 2 |
| Revision 35 Apple | 3 | 6 of 6 | 2 |
| Revision 35 verifier only | 3 | 6 of 6 | 0 |
| Revision 35 Apple, arms reversed | 3 | 6 of 6 | 1 |
| Revision 35 verifier only, arms reversed | 3 | 6 of 6 | 0 |

Reversals are a diagnostic on the same 42 inputs, not 42 new articles.
All three results swapped field order with the labels and values intact.
The same PMIDs were recovered on both paths: 11708589, 10816058 and
12660676. None became a verified comparison. Remaining examples include
mixed arm-first/value-first syntax, shared units, time-qualified endpoints
and nested interval notation. Do not tune on these 42 and reuse them as
a fresh acceptance set.

## Regressions

- Apple replays on ei-screen, ei-structure, ei-records and ei-cohort:
  unchanged retrieval and review sources, structured records, cohort
  links, provider decisions and verdicts across 140 articles. Complete
  references in review: 7/36, 11/39, 11/34, 11/31. Retained the six
  development rationales, 22 field checks, and both later cohort audits.
  The four scorers exit nonzero for no verified comparisons.
- Recomputed attribution on archived revision 31 Apple inputs: unchanged
  per-passage candidate and binding counts across 3,355 evaluated
  passages in 232 earlier articles. This was not fresh model inference.
- Window-second: 80 Apple questions unchanged, three positives retained.
  The entire Llama/Qwen and unrelated regression suites were not rerun.
- Apple and verifier-only: six paired-estimate controls and 15 rejection
  cases plus semantic endpoint, abbreviation, persistence and conflict
  checks passed. Retained 35 reconstruction checks, five direction checks,
  11 unsafe cohort joins, 275 prior attribution checks, 8/8 exact sourced
  answers and 8/8 required abstentions.
- ARM64 build, native Writer suite, offline WebKit, packaged offline asset
  checks, and strict ad-hoc signature verification passed. No manual
  review-panel UI test, notarization, DMG or release promotion.
  Candidate: .build/Apple-first/Revision-35/Ryzomatic Research Pro.app.

## Reproduction

Use the existing revision 34 inputs in Writer/evaluation and put each
pinned domain JSONL there as rctart-<domain>.jsonl. Run names tag
archives; they do not select a runtime. Use unused names for reruns.
The original baseline was captured before the revision 35 runtime edit.

```sh
ruby Writer/rct-art.rb
PAPER_SET=rctart PAPER_RUN=revision35 bash Writer/compare.sh papers apple verifier
ruby Writer/rct-art.rb revision34-apple revision35-apple revision35-verifier
PAPER_SET=rctart-reversed ruby Writer/rct-art.rb
PAPER_SET=rctart-reversed PAPER_RUN=revision35 bash Writer/compare.sh papers apple verifier
PAPER_SET=rctart-reversed ruby Writer/rct-art.rb revision35-apple revision35-verifier
PAPER_SET=structure-replay bash Writer/compare.sh papers verifier
PAPER_SET=window-second PAPER_RUN=revision35 bash Writer/compare.sh papers apple
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
```

Repeat the revision 34 Apple commands on the four full-text sets. Score
with AUDIT_STRUCTURE=1 AUDIT_COHORT=1 and both Apple archive names.
