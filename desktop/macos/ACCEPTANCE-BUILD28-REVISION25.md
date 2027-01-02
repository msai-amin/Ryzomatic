# Apple-first build 28: M7 evidence generation, revisions 24-25

**Retrieval improved; release blocked.** The held-out search recovered five
additional complete references, but no verified verdicts on the new material.
No P1 integration, threshold changes, model swaps, installation or DMGs.

## What changed

- Keep the original primary reader and all its supplements. Independently
  search up to 32 topical pages plus existing hit pages per selected book
  (at most three books). Form overlapping groups of two to four sentences
  using Apple's local tokenizer. Prefer distributed query coverage, measured
  results and contrasts; diversify overlapping candidates and combine the
  lexical and existing local reranker order. Keep up to six groups.
- Recover context around up to 13 clipped supplemental hits, with a 1,320
  UTF-16-unit limit. Require contiguous source offsets and matching book,
  digest, page, section, column, method and scan state. Exclude references,
  figures, cells and captions. Retain original text, boxes and minimum
  available confidence. No joining across a blank paragraph.
- Extra windows can furnish a verdict only through the existing linked
  proof checks. Preflight, exact anchors, attribution, relation, explicit
  negation, conflict and provider vetoes remain. Both the resolved statement
  and the source pair must meet the original thresholds (yes: entailment
  >= 0.90 and contradiction <= 0.10; no: contradiction >= 0.70 and
  entailment <= 0.30 with local negation). Unverified context can add at
  most three screened review links. It is not corroboration or an answer.

## Independent evidence

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations),
using existing human annotations and verifier approval for both label and
reasoning. Not new adjudication. One prompt per article; require unanimous
valid direction, a unique verbatim span at its annotated start, at least
two sentence segments of four or more words, and no normalized query or
long paragraph-prefix match to prior paper inputs. A multi-sentence
annotation does not prove every clause is logically necessary.

The first 26 articles came from the v2 test split. Revision 24 improved
top-three supplemental retrieval from 1 to 9 but left complete coverage
at 21. Inspection of misses informed revision 25, so these are development
results. The independent holdout used the first 36 hash-ordered eligible
v1 test article IDs after removing the entire v2 test split, then applied
the content and annotation filters, retaining 29. Both source and annotation
checksums were frozen before inference. No holdout tuning.

The model sees only article text, ID and a neutral question constructed
from intervention, outcome and comparator. Articles are indexed individually
with the desktop chunker and embeddings. Text lines are surrogate pages;
this is not PDF, OCR or whole-library document selection. The baseline is
the unchanged primary plus supplemental pool from the same run. A hit
requires **one passage containing the entire reference**, not matching
paragraph IDs or a union of fragments. All returned quotes were checked
against their original UTF-16 offsets.

| Retrieval | Development (26) | Blind (29) |
| --- | ---: | ---: |
| Primary top three | 13 | 13 |
| Old supplements top three | 1 | 0 |
| New context top three | 9 | 7 |
| Context limited to old top-three character budget | 8 | 6 |
| Original complete pool | 21 | 19 |
| Expanded complete pool | 24 | 24 |
| Complete reference in review links | 5 | 3 |
| Verified verdicts | 0 | 0 |

Apple and verifier-only matched on all blind retrieval counts. Coverage
rose from 65.5% to 82.8% (+17.2 percentage points). Of 29 references,
the expanded pool covered 5/5 decreased, 12/15 increased and 7/9
no-significant-difference outcomes. These are retrieval labels, not
classification accuracy. Apple declined one request; the offline verifier
declined none. No-significant-difference is not treated as a negative answer.

The blind pool grew from 658 to 1,133 candidate entries; top-three
supplemental text grew from 28,926 to 49,116 characters. The post-run
budget diagnostic truncates each question's ranked context stream at its
old top-three supplement length without concatenating hits. It is not a
latency benchmark. Original primary hits remain stronger at rank three.

## Preservation and next gate

- 216 earlier Apple questions and 160 PubMedQA questions reran against
  revision 23's fixed primary and supplemental paragraphs, with context
  search enabled. No changed answer text, primary IDs, polarity, provider
  status or lost alternative citations. Six previous explicit verdicts and
  both additional citations retained. Still zero verified negatives on
  the earlier 95 negative items. These replays are not fresh validation.
- In the 294-question suite, all 35 polar questions reran on each of
  Apple, verifier, Llama and Qwen with no changes. The other 259 were not
  rerun. Earlier false accepts and provider limitations remain unresolved.
- Both Apple and verifier-only passed 275 attribution controls, 8/8
  sourced answers, 8/8 refusals, source isolation, OCR confidence,
  boundary repair, linked-proof, conflict and review-only tests.
  Existing linked development answers: 3/12. Native arm64 build,
  Writer/test.sh, offline packaged WebKit, pinned models, and strict
  ad-hoc signature verification passed for the separate test app in
  .build/Apple-first/Revision-25.
- Next measure where complete retrieved spans are rejected and improve
  the binding of the intervention, comparator and observed outcome.
  Do not count a retrieved passage or review link as a verified answer.

## Reproduction

Use the pinned upstream commit and an isolated Writer/evaluation directory.
Fetch annotations_merged.csv, prompts_merged.csv, and the v1/v2 test ID
files (ev1_test_article_ids.txt and ev2_test_article_ids.txt in splits/)
with local ei- prefixes. For each sample, use the --files option below and
fetch those txt_files/ articles with ei- prefixes. Prior Writer paper inputs
are used for overlap checks. The cohort script verifies hashes. First run
ei, then ei-blind. The Swift runner refuses to overwrite results.

- `PAPER_SET=ei-blind ruby Writer/ei-evidence.rb --files`
- `PAPER_SET=ei-blind ruby Writer/ei-evidence.rb`
- `PAPER_SET=ei-blind PAPER_RUN=revision25 bash Writer/compare.sh papers apple verifier`
- `PAPER_SET=ei-blind ruby Writer/ei-evidence.rb revision25-apple` and repeat with revision25-verifier.
- For development compare `ruby Writer/ei-evidence.rb revision23-apple revision25-apple` with the archived baseline.
- Replay with `PAPER_SET=window-first PAPER_RUN=revision25 bash Writer/compare.sh papers apple`;
  repeat for window-second, window-third and window-abstracts. Use
  window-regression with verifier llama qwen apple. Run labels do not
  switch source code. The replay requires archived revision 23 inputs.
