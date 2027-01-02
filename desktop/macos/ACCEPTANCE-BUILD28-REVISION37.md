# Apple-first build 28: M7, revision 37

**Not ready for release.** More paired measurements are available for
review, but the 140 full-text questions still have zero verified
comparisons. The review parser cannot vote on answers. P1, model assets,
retrieval ranking, and evidence thresholds are unchanged.

## Measurement review

- TrialStatistics in Verification.swift keeps nested fractions,
  percentages, written integers (zero through ninety-nine), dispersion
  and confidence intervals together. Counts must fit the denominator
  and the printed percent must agree at the displayed precision.
  Blood pressure in systolic/diastolic notation is not a fraction.
- Preserve literal compound units, including mass/time rates, LBM
  notation and square exponents. Share a trailing unit only when the
  paired structure allows it. No magnitude conversion or invented text.
- Keep a single terminal, labelled effect and its stated confidence
  interval in a separate Reported contrast field. Check interval order,
  containment, ratio scale and level. Query reversal does not invert
  the source contrast. No significance or direction is inferred.
- An intermediate build dropped the existing survival pair for PMID
  12358871. The corrected parser isolates a log-rank test followed by
  a separate difference analysis without assigning either to the arms.
  The regression test also requires abstention on repeated ambiguous
  endpoint mentions.
- Positive decisions still require entailment >= 0.90 and contradiction
  <= 0.10. Negatives require contradiction >= 0.70, entailment <= 0.30
  and local negation. No changes to conflicting-source or provider vetoes.

## New external test

[CT-Corpus](https://github.com/ag-sc/CT-Corpus/tree/b1d9fcfc86ca028b6b0d6637619b07c3b1789d09/Data)
provides independently curated clinical-trial annotation graphs.
Writer/ctro.rb uses the diabetes subset, not the related glaucoma
material. It excludes prior IDs, result-text overlaps and the two
schema examples, requires two distinct arms, one drug identity per arm,
a common endpoint and two different point values in the same result
sentence. One sentence per article, ranked by mention coverage then
hash, with deterministic arm order. The 36 selected titles were unique;
an additional normalized title-prefix and sentence check against prior
local papers and Evidence Inference text found no overlaps. This is
not an exhaustive cross-database identifier mapping.

The inputs and labels were hash-pinned and both revision 36 baselines
captured before runtime changes. The first new test was scored after
freezing the parser. After the separate RCT-ART regression correction,
the same 36 cases were rerun with the same outcome, not counted twice.
Questions are generated from annotated names. The text is from the
corpus tokens, with decimal and sign spacing repaired. This tests
attribution given a sentence, not retrieval from the entire article.
The point scorer checks both labels, leading signed values and endpoint,
literal field evidence, and UTF-16 citation offsets. It does not grade
dispersion, units or causal conclusions as independently annotated.

| Set and scoring | Rev 36 Apple | Rev 37 Apple | Rev 37 verifier |
| --- | ---: | ---: | ---: |
| CT-Corpus, both point values | 3/36 | 4/36 | 4/36 |
| RCT-ART development, complete spans | 19/42 | 19/42 | 19/42 |
| RCT-ART prior reserve, complete spans | 3/25 | 12/25 | 12/25 |

- CT-Corpus: eight of eight returned arm points matched. The new record
  was PMID 28923291, 57% [25 of 44] versus 29% [14 of 48]. Apple
  declined three original prompts as before; verifier-only screened all
  36. Thirty-two articles still lacked complete pairs. Four successes
  do not establish general precision. This new gain concerns fractions;
  the other formats have control and/or earlier-corpus evidence only.
- [RCT-ART](https://github.com/jetsunwhitton/RCT-ART/tree/b927d688778e82b49429e707bf02da42eb59f9d1/datasets/3_gold_corpus/domains)
  is now development data. All prior exact pairs survived. The former
  reserve yielded 13 records with 25/26 exact arms. For PMID 12900807,
  the source reads "191 J/cm ( 2 )" but the annotation ends at "191 J/cm".
  Keeping the exponent fails the unchanged strict span scorer in both
  orders (exit 1). No points awarded for this pair.
- Reversed prompts preserved all emitted pairs, endpoints and qualifiers
  on both paths, with the two labels and values swapped. Provider
  declines can differ by order. No unverified numerical verdicts.
- Next priority: separate baseline, change and final values by endpoint,
  visit and analysis clause, especially signed percent changes versus
  event proportions. Revalidate on unused articles, not these 36.

## Regression and build

- Apple strict and verifier-only: 12 new examples in both orders, 21 new
  rejections, two log-rank cases, earlier statistics controls, 35
  reconstruction checks, 275 attribution cases, 8/8 sourced answers and
  8/8 required refusals passed. Apple window replay: no changes across
  80 questions and 451 contexts.
- Apple full text: unaltered citation content and offsets, links, review
  records, provider decisions and verdicts across 140. Complete review
  references 7/36, 11/39, 11/34, 11/31. Six rationales, 22 field checks
  and two cohort audits passed. All four scorers exit 1 because there
  are no verified comparisons. Separate archived replay: unchanged
  candidate and binding counts on 3,355 passages from 232 articles,
  not new model inference.
- ARM64 compile, native Writer tests, offline WebKit, packaged asset
  verification and strict ad-hoc signature passed. Local test app only:
  .build/Apple-first/Revision-37/Ryzomatic Research Pro.app.
  No DMG, notarization, release promotion or unrelated engine rerun.

## Reproduction

Place [AnnotatedCorpus.zip](https://raw.githubusercontent.com/ag-sc/CT-Corpus/b1d9fcfc86ca028b6b0d6637619b07c3b1789d09/Data/AnnotatedCorpus.zip)
in Writer/evaluation as ct-corpus37.zip alongside the existing revision
36 benchmark files. The scripts fail on changed corpus or sample hashes.
The corrected run tag is revision371; revision37 was the initial run.
Tags name immutable files, not versions of the source. Use a new tag to
rerun and substitute it when scoring. Final Verification.swift SHA-256:
d4d3ce52fed5185c2aa66b64cc4902bfbba4e18201275da82628f1d9a9e4b47e.

```sh
ruby Writer/ctro.rb
PAPER_SET=ctro PAPER_RUN=revision371 bash Writer/compare.sh papers apple verifier
ruby Writer/ctro.rb revision36-apple revision36-verifier revision371-apple revision371-verifier
PAPER_SET=ctro-reversed ruby Writer/ctro.rb
PAPER_SET=ctro-reversed PAPER_RUN=revision371 bash Writer/compare.sh papers apple verifier
PAPER_SET=ctro-reversed ruby Writer/ctro.rb revision371-apple revision371-verifier
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
PAPER_SET=structure-replay bash Writer/compare.sh papers verifier
PAPER_SET=window-second PAPER_RUN=revision371 bash Writer/compare.sh papers apple
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

Repeat revision 36's RCT-ART and four Evidence Inference commands using
the corrected tag and revision36-apple as baseline. Use AUDIT_STRUCTURE=1
and AUDIT_COHORT=1 for the full-text audits.
