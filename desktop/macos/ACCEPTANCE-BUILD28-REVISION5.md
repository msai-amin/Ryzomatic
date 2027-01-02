# Apple-first build 28: revision 5

Follow-up: [revision 6 numerical verification and disjoint audit](ACCEPTANCE-BUILD28-REVISION6.md).

**Test candidate only.** Compare with [revision 4](ACCEPTANCE-BUILD28-REVISION4.md).
The 32-paper development set was used for diagnosis. It is not fresh
validation. Scores are strict Pro results with the named draft provider,
not standalone model accuracy. The independent reader sees paragraphs,
not the label manifest. Exact answers require a normalized reference
match and a literal source span, not independent verification of every
inference or a test of PDF layout.

## Development targets

| Strict path | Development exact (r4 to r5) | Fresh exact (r4 to r5) | Fresh answered | Fresh false accepts |
| --- | ---: | ---: | ---: | ---: |
| Apple | 11 to 15 | 3 to 3 | 7 | 1 |
| Verifier only | 11 to 15 | 3 to 3 | 7 | 1 |
| Llama | 11 to 15 | 3 to 3 | 7 | 1 |
| Qwen | 10 to 14 | 4 to 4 | 8 | 1 |

Each denominator is 16: exact and answered use the positives, false
accepts use the negatives. Each strict path refused all 16 development
negatives. The fresh paper scores show no measurable improvement.

All four strict paths retained every prior exact match, its paragraph
and previously answered positive across the original 118 papers. Each
refused all 54 unsupported questions there. The original and former
blind gates passed. The development gate failed on the Apple block;
the fresh gate failed on the shared false accept.

Apple moved from 11/16 to 15/16 exact. Top-three retrieval stayed at
6/16; expanded retrieval moved from 15/16 to 16/16. The focused reader
can now identify a dataset with an expanded abbreviation, distinguish
both settings of a baseline model, and use an explicit publication
language in a passage about analyzed data.

The corpus answer is qualified. A named audio corpus is linked to the
embedding vocabulary in the same study. This does not prove that all
training data came from that source. A publication language is likewise
not necessarily a complete inventory of languages in the study.

One target remains unresolved (2002.08902). Apple still declines the
question about the lowest-performing model. No alternate generator, retry
or credit as a correct refusal. The development scorer exits nonzero.

## Fresh validation

Source: [QASPER v0.3 development split](https://qasper-dataset.s3.us-west-2.amazonaws.com/qasper-train-dev-v0.3.tgz).
One question per paper. The selector excludes the previous QASPER test
archive by document ID and normalized title, including all 118 research
and 16 proofreading papers. No repeated normalized questions were found
against the earlier research sets. This establishes disjointness from
the Writer evaluation, not absence from model training or other projects.
It is the same English NLP domain, not an independent cross-domain test.

The input and manifest hashes were fixed before model evaluation.
Sixteen questions have an agreed extractive answer; another sixteen
are unanimously labeled unanswerable. Both builds use the same documents
and the same scoring rules. The fresh set was not used to adjust the
reader after scoring. The release gate stays closed for false accepts.

Primary retrieval contained 10/16 fresh answers; expanded retrieval
contained 11/16. The five missing references concern an embedding
dimension, predictive features, languages, a model variant and dataset
names. Of the eleven retrieved, Apple returned three exact spans, one
different answer and seven abstentions. Merely increasing retrieval
depth would not address all the errors.

Failure 1909.01383: the passage counts 700 **examples**, not human
evaluators. The cited number is literal but the counted entity is wrong.
A future numeric check should distinguish people from items and be
tested on newly reserved documents. Do not reuse these papers as blind
validation after remediation.

## Desktop checks

Apple with the Pro verifier and verifier alone each passed 8/8 sourced
positive and 8/8 negative controls. Added controls check language, baseline
and corpus misattribution. Real abstract proofreading unchanged/restored
counts out of 16 remained Apple 11/11, Llama 12/5 and Qwen 16/15.
BYO import, duplicate and bad header rejection, private and loopback
generation, removal and isolation passed. The offline Writer suite passed
including 300 pages, right-click actions, citation and linked field fixtures,
equations, tracked changes and PDF export.

Separate arm64 Research Pro candidate: `.build/Apple-first/Revision-5/`.
The pinned research asset check, ad-hoc signature verification and
network-denied WebKit tests passed. No P1 changes, installation,
notarization or DMG rebuild.

## Reproduction

Use the isolated Writer worktree and the build 28 prerequisites. Put the
linked archive at `Writer/evaluation/qasper-train-dev.tgz`. Run
`PAPER_SET=fresh node Writer/papers.mjs` once. Use the saved revision 4
results from before the reader changes. Fresh results refuse overwrite;
do not recreate revision 4 baselines with revision 5 logic.

Run for each of `original`, `holdout`, `blind`, and `fresh`:

    PAPER_SET=fresh PAPER_RUN=revision5 bash Writer/compare.sh papers verifier apple llama qwen
    PAPER_SET=fresh node Writer/papers.mjs revision5-verifier revision5-apple revision5-llama revision5-qwen

    bash build.sh
    bash Writer/test.sh
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict
    bash Writer/compare.sh papers edits-apple edits-llama edits-qwen byo
    bash Writer/package-offline.sh Research-Pro --candidate
