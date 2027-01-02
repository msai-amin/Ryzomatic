# Apple-first build 28: M7, revision 36

**Release gate not passed.** On 25 previously reserved articles, exact
two-arm measurement records rose from 0 to 3 (12%). Both Apple and
verifier-only recovered the same three. These are review records, not
verified academic answers. The full-text comparison gate still fails.

## Scope

- Verification.swift, TrialStatistics: match both arm-first and
  value-first clauses, including mixed order within a sentence. Parallel
  lists require an explicit order cue. Keep a shared trailing unit in a
  separate literal field only for a matched list or an explicit paired
  change construction. Never append inferred text to the source value.
- Parse paired count/percentage forms, dispersion, time units, and
  bracketed confidence intervals. Check interval bounds around the point,
  confidence levels, unit agreement, and valid percentages. Keep a
  labelled between-arm difference or test block separate. Reject partial
  intervals, conflicting visits, and inequalities presented as estimates.
- Retain the literal time-qualified endpoint or separately cited visit.
  The visit relation must agree with the request. An arm-specific time
  cannot qualify the other arm. No change to the underlying research
  models, retrieval ranking, answer verification logic, evidence thresholds
  or P1 worktree. The review parser does not provide inference votes.

## Independent test

Used the 25 remaining articles in the pinned
[RCT-ART gold corpus](https://github.com/jetsunwhitton/RCT-ART/tree/b927d688778e82b49429e707bf02da42eb59f9d1/datasets/3_gold_corpus/domains)
selection from revision 35. Verified distinct PubMed IDs and normalized
sentence text against the original 42. The input and reference hashes
were frozen in Writer/rct-art.rb before parser changes. Captured
revision 35 baselines before editing. Only the 42 development examples
and synthetic controls were inspected until revision 36 was frozen.

This is one result sentence per article, with treatment and outcome names
in the question. RCT-ART annotates measurement links, not causal verdicts.
A hit requires the endpoint and both correctly labelled measurement spans,
using revision 35's normalization. Values, test text, visits and shared
units must remain literal. The scorer also checks source offsets and
the absence of an answer from an unverified record.

| Set | Rev 35 exact | Rev 36 Apple | Rev 36 verifier |
| --- | ---: | ---: | ---: |
| Reserved 25 | 0/25 | 3/25 | 3/25 |
| Development 42 | 3/42 | 19/42 | 19/42 |

- On the 25, both paths screened all 25, emitted three pairs with six
  exact arm values and left 22 without a complete pair. PMID 14998846
  already had the correct numbers but lacked "of subjects" on one
  value; the revision 35 scorer flags the incomplete span and exits
  nonzero. The new pairs were a 15-year endpoint (12123333) and a
  median follow-up with shared months (11136837). No new claim of
  general precision follows from three successes.
- On the 42, both paths retained all three previous exact pairs and
  added 16. Apple declined two prompts, as before. One development
  source ended in a truncated dispersion expression; the final parser
  withheld it, unlike an intermediate 20/42 run.
- Reversing the two queried roles preserved the 19 and three pairs,
  their exact labels, values and qualifier fields on both paths. This
  is a consistency test, not an additional independent sample.
- Post-run inspection of the 22 misses found examples with percentages
  followed by raw fractions, spelled-out counts, compound units, censoring
  ranges and secondary effect estimates. This reserve is now exhausted.
  Future independent validation needs a new selection or dataset.

## Regression checks

- Apple and verifier-only: 12 new mixed examples tested in both orders,
  17 new rejection cases, earlier six statistical pairs and 15 rejections,
  cohort controls, 35 reconstruction controls, 275 attribution checks,
  8/8 sourced answers and 8/8 required abstentions passed.
- Apple unchanged on 80 window-second questions, including three positive
  results. Full-text Apple replay retained prior sources, reconstruction
  and cohort records, provider decisions and verdicts on 140 articles.
  Complete review references: 7/36, 11/39, 11/34 and 11/31. The six
  earlier rationales, 22 field assertions and both cohort audits passed.
  All four academic scoring runs exit nonzero: zero verified comparisons.
- Archived attribution replay: unchanged per-passage candidate and
  binding counts on 3,355 passages from 232 earlier articles. This
  reused saved inputs; it was not fresh model inference.
- ARM64 build, native Writer suite, network-denied WebKit, pinned asset
  checks and strict ad-hoc signature verification passed. Candidate:
  .build/Apple-first/Revision-36/Ryzomatic Research Pro.app.
  No release promotion, DMG, notarization or unrelated model reruns.

## Reproduction

Use revision 35's pinned files, original rctart-papers.json and archives.
Names tag output files, not source versions. Use unused names on rerun.
For each of rctart, rctart-reversed, rctart-held, rctart-held-reversed,
materialize inputs before running the comparison. Score the original
order before the reversed one. For example:

```sh
PAPER_SET=rctart-held ruby Writer/rct-art.rb
PAPER_SET=rctart-held PAPER_RUN=revision36 bash Writer/compare.sh papers apple verifier
PAPER_SET=rctart-held ruby Writer/rct-art.rb revision36-apple revision36-verifier
PAPER_SET=rctart-held-reversed ruby Writer/rct-art.rb
PAPER_SET=rctart-held-reversed PAPER_RUN=revision36 bash Writer/compare.sh papers apple verifier
PAPER_SET=rctart-held-reversed ruby Writer/rct-art.rb revision36-apple revision36-verifier
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
```

Repeat the revision 35 window and full-text commands with the new run
name. Set AUDIT_STRUCTURE=1 and AUDIT_COHORT=1 for the earlier audits.
