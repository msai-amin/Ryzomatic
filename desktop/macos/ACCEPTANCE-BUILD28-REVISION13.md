# Apple-first build 28: revision 13

**Test candidate only. Release blocked.** The largest measured development
blocker, yes/no parsing, no longer stops any of the original 32 answerable
items at their annotated passages. This does not solve general answerability:
one new verified answer on development, none on the untouched papers.
P1 is unchanged.

## Apple results

| Metric | Original 38 papers, before to after | Fresh 16, before to after |
| --- | ---: | ---: |
| Reference paragraph in pool | 28 to 28 /32 | 11 to 11 /16 |
| Answerable question with quote | 10 to 11 /32 | 5 to 5 /16 |
| Annotated paragraph cited | 3 to 4 /32 | 0 to 0 /16 |
| Correct explicit verdict and citation | 0 to 1 /32 | 0 to 0 /16 |
| Quote on unsupported question | 1 to 1 /6 | Not sampled |

The recovery was a yes answer about classification outperforming regression.
The paper explicitly compares both approaches. The citation retains the
authors' qualification about annotation quality. No negative verdict was
recovered. Do not estimate precision from one verdict.

The prior papers are now development data. The fresh sample used eight yes
and eight no QASPER items with existing body evidence, excluding earlier
IDs, normalized titles and questions. Input and label hashes were pinned
before baseline inference. No fresh labels were used for tuning. This is
document-disjoint evaluation, not new independent human adjudication or
assurance about model pretraining. Single annotations are allowed. These
are article-text tests, not PDF layout tests. A retrieved paragraph ID
does not guarantee its decisive words occur within the 1,200-character
benchmark excerpt.

## Where evidence stopped

Counts below use the furthest stage of an annotated paragraph per answerable
question. They are not counts of all distractor passages.

| Stage | Development 12 | Development 13 | Fresh 12 | Fresh 13 |
| --- | ---: | ---: | ---: | ---: |
| Not retrieved | 4 | 4 | 5 | 5 |
| Initial reader | 9 | 0 | 3 | 0 |
| Question parsing | 12 | 0 | 5 | 6 |
| Preflight screening | 0 | 3 | 0 | 0 |
| Attribution | 7 | 24 | 3 | 5 |
| Selected | 0 | 1 | 0 | 0 |

The fresh parsing count rose because previously blocked items can now reach
the parser. All 336 fresh sentence-window attribution rejections were missing
required terms, including windows outside annotated paragraphs. The major
remaining issues occur before inference, not at the numerical thresholds.
Next: separate essential entities and predicates from optional modifiers,
while retaining checks on negation, quantifiers and comparator direction.

## Changes and checks

- The reader records each candidate's book, page, terminal outcome, window
  rejection counts and inference scores when reached. The trace itself
  contains no copied question or passage text. The diagnostic harness also
  stores answer text in its usual separate field.
- Added author-subject parsing, more action verbs, scope checks and directional
  comparison normalization. A failed initial span can now be followed by
  independently screened statement verification. Provider refusal,
  contradiction and ambiguity remain terminal. Thresholds unchanged.
- The instrumented revision 12 rerun reproduced all prior Apple text on
  transfer and sensitivity. All 478 candidate records across 54 papers
  matched their ordered pools. Replaying the final attribution subcodes
  reproduced the archived window rejection counts.
- The earlier 294 questions reran 35 polar cases per path and reused 259
  unaffected rows. All 36 QASPER comparisons across Apple, verifier, Llama
  and Qwen retained exact answers, citations and coverage without new
  unsupported accepts. Abstract controls stayed at 18/18 exact and 0/18
  false accepts. The existing provider block and unanswered release gates
  remain. Older polar-only cohorts outside this suite were not rerun.
- Native build, Writer/test.sh, Apple and verifier controls, and git diff
  checks passed. The controls include 24 attribution cases and explicit
  checks for terminal refusals, citation integrity and comparison direction.

## Reproduction

Use desktop/macos with the prior archives, assets and timestamped test
results. Do not overwrite first runs.

- Prepare inputs with `PAPER_SET=trace node Writer/polar-evidence.mjs`.
  The trace12 baseline uses the instrumented revision 12 decision rules,
  not just a different filename on revision 13.
- Run `PAPER_SET=trace PAPER_RUN=revision13 bash Writer/compare.sh papers apple`
  on clean output paths, then use trace-development for transfer and sensitivity.
- Score with `PAPER_SET=trace node Writer/polar-evidence.mjs trace12-apple revision13-apple --detail`
  and repeat for transfer and sensitivity. Nonzero gates are expected.
- Run `PAPER_SET=trace-audit bash Writer/compare.sh papers verifier` once
  for attribution detail; this reads stored candidate IDs and windows.
- Earlier suites: `PAPER_SET=evidence-regression PAPER_RUN=revision13 bash Writer/compare.sh papers verifier llama qwen apple`
  followed by the existing papers.mjs and cross-domain.mjs scorers.
