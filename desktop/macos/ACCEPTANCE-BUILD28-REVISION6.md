# Apple-first build 28: revision 6

**Test candidate only.** Revision 6 fixes a numerical attribution error
and improves retrieval on the [previous validation set](ACCEPTANCE-BUILD28-REVISION5.md).
It does not improve accuracy or refusal on newly reserved papers. The
fresh-paper and Apple provider gates remain open.

## Strict results

Exact answers use literal cited spans and whitespace-normalized references.
These are Pro verification paths, not standalone generator scores. The
verifier-only path has no generator draft. Each cell is revision 5 to 6.

| Strict path | Previous 32 papers, exact /16 | Reserved 20 papers, exact /16 | Reserved false accepts /4 |
| --- | ---: | ---: | ---: |
| Apple | 3 to 10 | 5 to 5 | 2 to 2 |
| Verifier only | 3 to 10 | 4 to 4 | 2 to 2 |
| Llama | 3 to 10 | 4 to 4 | 2 to 2 |
| Qwen | 4 to 9 | 6 to 6 | 2 to 2 |

The earlier 32 papers (runner name `fresh`) are development data now.
Each path reduced false accepts from one to zero out of 16. Expanded
reference recall increased from 11 to 15 of 16; top-three recall stayed
at 10. The 700 examples in 1909.01383 no longer count as evaluators.
New retrieval cues include vector dimensions, model variants, feature
importance and study databases. Focused readings still require source
preflight, independent extraction and a literal span.

Across the 150 previous papers no strict path lost a previously exact
answer, its source paragraph or coverage of a previously answered positive.
All 70 prior negatives were refused per path. Apple still declined one
positive on 2002.08902. The original, former blind and previous validation
gates passed. The older development gate failed on that provider decline,
and the reserved gate failed on two false accepts. All four final reruns
of the 20 count questions reproduced the full-run evidence pools, text
and citations.

## Reserved papers

The `unseen` split uses the [QASPER v0.3 development archive](https://qasper-dataset.s3.us-west-2.amazonaws.com/qasper-train-dev-v0.3.tgz).
It excludes the earlier test archive by ID and normalized title, then
excludes the previous development sample and repeated questions. One
candidate negative repeated a question, leaving four unanimous negatives.
The split includes 16 agreed extractive positives, one question per
paper. Input and label hashes were frozen before either run. The Swift
runner receives no labels. This tests new documents in the same NLP
domain, not generalization across scientific disciplines.

Top-three recall remained 11/16 and expanded recall remained 13/16.
Each path made the same two false accepts:

- 2001.03131: a reference to benchmarking did not establish the outcome
  of a comparison with prior systems.
- 1611.04798: using different hyperparameters did not establish automatic
  optimization.

The sample is too small for a population estimate. No rule was developed
from these two errors. Retire this split as blind data before using it
for further development. A literal citation alone does not verify a claim.

## Count audit

The verifier checks the entity attached to a count and rejects incompatible
units, percentages presented as counts and ambiguous repeated values.
These are conservative English-language rules, not a general unit parser.
The direct tests cover people versus objects, specific roles, count labels,
thousands separators, percentages and digits embedded in identifiers.

The separate unit audit samples 20 person counts and 20 object counts
from 40 QASPER training papers disjoint by ID and normalized title from
both development and test archives. It pairs each literal number with
the observed noun and a deliberately wrong noun. Initially 38/40 matching
counts passed and 40/40 mismatches were rejected. One extraction wrongly
treated "round 1, workers" as a number phrase. Another found the digit
in E2 before "2 speakers". After tightening the audit selector and
matching whole numeric tokens, 40/40 matches passed and 40/40 mismatches
were rejected. These are generated contrasts, not independent QA scores.

## Desktop checks

The verifier alone and Apple plus verifier passed eight sourced answers
and eight abstentions each. The 14 direct numerical checks passed. The
network-denied Writer suite passed PDF secondary clicks, WebKit selection
delivery, tracked edits, Zotero fixtures, equations, PDF export and the
300-page document. These were local fixtures, not live Word or Zotero
sessions. Provider proofreading and BYO compatibility were not rebenchmarked
in this revision.

The separate arm64 Research Pro app under `.build/Apple-first/Revision-6/`
passed pinned model, ad-hoc signature and offline WebKit checks. No P1
edits, installation, notarization or DMG rebuild.

## Reproduction

Use the Writer worktree in `desktop/macos`, the two pinned QASPER archives,
revision 5 results and the existing offline assets. Preserve the first
validation runs. The corrected model-comparison routing was rerun on the
full original split as revision6b; the overlapping query occurred only
there. Other splits use revision6. The final boundary patch is checked
on all count questions against the full runs.

    PAPER_SET=unseen node Writer/papers.mjs
    PAPER_SET=unseen PAPER_RUN=revision6 bash Writer/compare.sh papers verifier apple llama qwen
    PAPER_SET=unseen node Writer/papers.mjs revision6-verifier revision6-apple revision6-llama revision6-qwen
    PAPER_SET=counts PAPER_RUN=revision6 bash Writer/compare.sh papers verifier llama qwen apple
    node Writer/papers.mjs --check-counts
    bash Writer/compare.sh checks
    node Writer/count-audit.mjs
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict
    bash build.sh
    bash Writer/test.sh
    bash Writer/package-offline.sh Research-Pro --candidate
