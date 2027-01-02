# Apple-first build 28: revision 9

**Test candidate only.** The development results improve over
[revision 8](ACCEPTANCE-BUILD28-REVISION8.md), but fresh Apple exact
accuracy and refusal do not improve. Do not release. P1 remains separate.

## Changes

Strict verification screens for mismatches between a requested role and a
cited span: languages vs genres, task vs dataset, generic vs named entities,
effects vs definitions, capabilities vs identities, observed vs required
amounts. These are bounded lexical checks, not a general entailment guarantee.
For previously uncovered question types, add up to seven secondary passages
about explanations, representations, results or attribution. The primary
ranker, prior retrieval pools and refusal thresholds are preserved.

The [source review](Writer/ANSWER-REVIEW-BUILD28-R9.md) examines all nine
flagged Apple spans. This is a second pass against the papers, **not**
independent human adjudication. No evaluation labels changed.

## Apple, paired full-text results

| Sample | Reference in pool | Exact | False accepts |
| --- | ---: | ---: | ---: |
| Development, 24 papers | 8 to 11 /12 | 0 to 0 /12 | 3 to 0 /12 |
| Focused development, 16 papers | 5 to 7 /8 | 0 to 0 /8 | 6 to 1 /8 |
| Reserved, 24 papers | 6 to 6 /12 | 2 to 2 /12 | 2 to 2 /12 |

The news corpus description (2002.11402) remains disputed and counted as
wrong. On the development sets retrieval reached 18/20, but returning a
longer span for a feature list still missed the literal reference. On the
reserved set more retrieval did not establish that a justification actually
explained the requested method choice. No claims of broader generalization.

The reserved set uses QASPER v0.3 train article text, sampled by seeded ID
ordering after filtering on question vocabulary (research roles) and excluding
earlier papers and questions. It contains 12 extractive and 12 unanswerable
items; single annotations permitted, abstract answers excluded. The 234
QASPER IDs are distinct; all 252 normalized titles including the OpenAlex
sample are distinct. Input and label hashes were pinned before running the
baseline. Model inputs omit references. No tuning on reserved output.

## Regression checks

Revision 9 reran all 64 development and reserved questions per path. On
the earlier 170 QASPER questions, 49 potentially affected items per path
were rerun and 121 were reused. The 36 prior abstract questions did not
reach the new logic; their archived scores remain 18/18 exact with 0/18
false accepts, not a fresh test. All 32 paired QASPER comparisons across
eight sets and four paths retained prior exact answers, their source IDs,
positive coverage and retrieval pools, with no newly accepted negatives.

| Strict Pro path | Earlier exact /96 | Earlier false accepts /74 | Development false accepts /20 | Reserved exact /12 | Reserved false accepts /12 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Apple | 57 | 0 | 1 | 2 | 2 |
| Verifier only | 53 | 0 | 1 | 2 | 2 |
| Llama | 53 | 0 | 1 | 2 | 2 |
| Qwen | 56 | 0 | 2 | 2 | 3 |

All gained one earlier exact answer (1906.05685). Qwen also gained one
development exact answer (1909.00338). Apple's earlier provider block
on 2002.08902 recurred and is counted separately. Apple's fresh positive
coverage rose from 6/12 to 7/12, not an exact gain. Both fresh false
accepts were polar questions: training speed vs the wrong comparator
(1910.10324) and practicality vs decidability (2002.02492). Prioritize
checking both the subject and requested predicate before accepting a
yes/no answer. Validate subsequent changes on different papers.

Both Apple and verifier-only controls passed 12 answer-type contrasts,
13 claim checks, 12 boundary checks, 14 numerical checks, 8/8 sourced
answers and 8/8 refusals. Native build and Writer/test.sh passed, including
offline WebKit, citation fields, PDF actions and 300-page editing.

## Reproduction

From desktop/macos with the pinned archives, models and revision 8 outputs:

- Prepare the new data with `PAPER_SET=reserved node Writer/papers.mjs`.
  Revision 8 baseline inference requires the prior app sources.
- Run `PAPER_SET=reserved PAPER_RUN=revision9 bash Writer/compare.sh papers verifier apple llama qwen`
  on clean output paths. Also run full and focused. Use `ROLE_DELTA=1`
  for original, holdout, blind, fresh, unseen, cross.
- Score `PAPER_SET=reserved node Writer/papers.mjs revision9-verifier revision9-apple revision9-llama revision9-qwen`
  and repeat per sample, using Writer/cross-domain.mjs for cross. Review
  strict results separately from drafts. Provider blocks fail the gate;
  they do not count as correct evidence refusals.
