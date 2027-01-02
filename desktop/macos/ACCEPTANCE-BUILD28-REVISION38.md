# Apple-first build 28: M7, revision 38

**Release gate not passed.** On 23 fresh articles, both paths matched
three paper-signed point pairs rather than two. The unchanged annotated
point score remains 2/23. None of the 140 full-text requests produced
a verified comparison. One development question exposed an Apple
provider decline that depends on arm order. P1 was not changed.

## Scope

- Verification.swift, TrialStatistics: distinguish baseline, change,
  percentage or relative change, and final measurements. Match explicit
  endpoint qualifiers, preserve the quoted phase and visit, and keep
  both treatment names bound to their own measurements. Independently
  labelled clauses may supply a requested phase or visit. Require one
  matching record; never borrow an arm from another clause.
- A baseline and a follow-up reported separately for each arm can
  supply the requested observation only with matching visits, units
  and parallel structure. Never calculate a missing delta. "At", "by",
  "after", "within" and "over" remain distinct. A particular week
  is not assumed to be the final visit.
- Keep the printed signs, including spaced and Unicode minus signs.
  Signed percent changes and their intervals are checked as deltas
  within [-100,100]; ordinary proportions retain [0,100]. A percent
  unit alone does not identify a relative effect. An unqualified
  request may show a clearly labelled signed change for review.
  Keep an explicit between-group difference with its own interval
  separate from both treatment values.
- This is review-only attribution following abstention. The provider
  veto, conflict handling, original source checks, model assets and
  inference rules remain intact. Positive entailment >= 0.90 and
  contradiction <= 0.10; negative contradiction >= 0.70 with entailment
  <= 0.30 and explicit local negation. No new source of answer votes.

## Fresh test

Used the remaining 23 eligible diabetes articles in the pinned
[CT-Corpus](https://github.com/ag-sc/CT-Corpus/tree/b1d9fcfc86ca028b6b0d6637619b07c3b1789d09/Data)
selection, after the first 36 from revision 37. The ID and sentence
checks excluded previous articles; the 23 titles were distinct and a
supplementary normalized title-prefix and sentence check found no local
overlap. This is not an exhaustive database crosswalk. This selection
is now exhausted.

Writer/ctro.rb pins the input, original labels and source-sign audit.
The source audit additionally checks the token immediately before the
annotated change value for a sign. It does not discard signs or use
absolute values. It supplements the exact raw annotation score, not
replaces it. Hashes and revision 37 runs were captured before parser
changes. No runtime tuning followed opening the fresh results. The
scorer now logs all asymmetries before exiting nonzero rather than
stopping at the first. The checks have not been waived.

| Two-arm score, original question order | Prior Apple / verifier | New Apple | New verifier |
| --- | ---: | ---: | ---: |
| Fresh 23, original annotations | 2 / 2 | 2 | 2 |
| Fresh 23, source signs | 2 / 2 | 3 | 3 |
| Earlier 36, original annotations | 4 / 4 | 4 | 4 |
| Earlier 36, source signs | 4 / 4 | 5 | 6 |
| RCT-ART 42, exact spans | 19 / 19 | 19 | 19 |
| RCT-ART prior reserve 25, exact spans | 12 / 12 | 12 | 12 |

- Fresh PMID 29362626: the printed changes were -18.48 and -20.53
  mg/dL with different dispersions. Both paths retained both signs,
  spreads and labels. Both raw annotations omit the minus sign. No
  treatment-order mismatch in the fresh sample. Twenty articles still
  lack complete records. Of 14 annotated ChangeValue questions, one
  has a source-signed pair. These are single result sentences with
  supplied entity names, not independent validation of every time
  qualifier, baseline or final value, and not full-paper retrieval.
- Development PMID 28548024: both paths preserved -0.30% and -0.48%,
  the 54-week visit, the change-from-baseline description and the
  distinct 0.18% contrast with its 95% interval. The reference slots
  again omit the signs. For PMID 24205943 the verifier retained
  0.2 and -0.6 kg. Apple declined the original prompt in both revisions,
  but returned the review record for the reversed prompt. The reversed
  Apple source score is 6/36. The symmetry gate fails; no bypass of
  the provider decision. The verifier was symmetric.
- The CT-Corpus strict scorers exit 1 for the discrepancies above.
  RCT-ART orders agree. Its 25-article scorer still exits 1 for the
  prior PMID 12900807 square-exponent span disagreement. All prior
  direct-order records and linked evidence survived comparison of
  content and locations, disregarding per-run book and digest IDs.

## Regression checks

- Apple strict and verifier-only passed 19 new phase/visit cases in
  both orders, 35 unsafe cases and a signed-change abstention check.
  Prior nested measurements, cohort and reconstruction tests, 275
  attribution checks, 8/8 exact sourced answers and 8/8 required
  abstentions passed on both paths.
- Window replay: zero changes over 80 Apple questions, 451 contexts.
  Archived attribution replay: unchanged candidates and bindings for
  3,355 passages in 232 articles. This reused previously saved inputs.
- Full-text Apple: prior evidence, links, offsets, review content,
  provider decisions and verdicts retained across 140 cases. Complete
  review references: 7/36, 11/39, 11/34, 11/31. All six rationales,
  22 field checks and both cohort audits passed. Four scoring commands
  exit 1 for zero verified comparisons.
- Native Writer tests, network-denied WebKit, ARM64 build, pinned
  offline asset checks and strict ad-hoc signature verification passed.
  Local test app: .build/Apple-first/Revision-38/Ryzomatic Research Pro.app.
  No DMG, notarization, promotion or unrelated engine changes.

## Reproduction

Use revision 37's pinned files and benchmark archives. Prior run tag:
revision371. New tag: revision38. Use unused tags to repeat inference;
tags name archives and do not select the source revision. Runtime SHA-256
for Verification.swift:
6bdca8a3b99ba337b1d28e27b0ea6b84625d72ee8ce7e8d24f7d9221121a7eda.

```sh
PAPER_SET=ctro-held ruby Writer/ctro.rb
PAPER_SET=ctro-held PAPER_RUN=revision38 bash Writer/compare.sh papers apple verifier
PAPER_SET=ctro-held ruby Writer/ctro.rb revision371-apple revision371-verifier revision38-apple revision38-verifier
PAPER_SET=ctro-held-reversed ruby Writer/ctro.rb
PAPER_SET=ctro-held-reversed PAPER_RUN=revision38 bash Writer/compare.sh papers apple verifier
PAPER_SET=ctro-held-reversed ruby Writer/ctro.rb revision38-apple revision38-verifier
```

Repeat the revision 37 development, RCT-ART, Evidence Inference,
window, archived replay, controls and build commands with these tags.
Next: investigate the order-dependent decline without weakening the
veto. Evaluate multi-endpoint reports with parallel converted units and
visit-specific analyses on a different document-disjoint corpus.
