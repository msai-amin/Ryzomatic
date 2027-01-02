# Apple-first build 28: revision 4

Follow-up: [revision 5 and fresh document-disjoint validation](ACCEPTANCE-BUILD28-REVISION5.md).

**Local test candidate, not a release.** The [revision 3](ACCEPTANCE-BUILD28-REVISION3.md)
development holdout was used for diagnosis. Results measure regression
performance, not independent scientific validation. The archive, question
IDs, reference labels and original top-three retrieval have not changed.
The Swift runner sees questions and source text but no gold answers.

## Academic evidence

| Strict path | Holdout exact, before to now | Answered /16 | False accepts /16 | Provider blocks |
| --- | ---: | ---: | ---: | ---: |
| Verifier only | 0 to 11 | 13 | 0 | 0 |
| Apple Intelligence | 0 to 11 | 13 | 0 | 1 |
| Llama 3.2 1B | 0 to 11 | 13 | 0 | 0 |
| Qwen 3 8B | 0 to 10 | 12 | 0 | 0 |

On the original 64 papers Apple and Qwen retained 20/32 exact, Llama
and verifier alone retained 18/32. Across 118 papers each strict path
refused all 54 unsupported questions. No previously answered positive,
exact answer or source paragraph for an exact answer was lost. The
original and former blind scorers passed. The holdout scorer failed
only on the provider block documented below.

The 22-paper former blind sample retained 6/16 exact for Apple and
Qwen, 5/16 for Llama and verifier alone. All four refused 6/6 unsupported
questions. These are strict results: proposal-only Apple and Qwen still
accepted 5 and 4 unsupported questions on the development holdout.

On the 32-paper development split, primary recall stayed at 6/16 and
expanded recall improved from 10/16 to 15/16. Search now considers
study-specific evidence such as input-language restrictions, agreement
statistics and text domains. A second reading can recover a source phrase
with its unit or abbreviation, or remove a citation suffix from a model
name. A literal source span is still required. Context-based inferences
are not assigned a new confidence score.

## Apple refusal

The Apple SDK still declines the question about the lowest-performing
model in paper 2002.08902. Guardrail and refusal errors in span proposals
now end that request with a visible provider status, no citation, no
second search and no provider substitution. A mock provider verified the
single-call behavior. The draft and strict benchmarks make separate calls;
the same question is blocked in both. This is **not** a correct refusal
for lack of evidence. It stays in the denominator, and the acceptance
scorer exits nonzero on a provider block.

The other four Apple misses require different follow-up:

- 1807.08089: a corpus description instead of the named dataset. The
  audio archive and text training data require disambiguation.
- 1603.09405: an adjective instead of the full evaluation dataset name.
- 2004.04060: the verifier did not establish the requested baseline.
- 1905.08067: the reference language is absent from the retrieved passages.

Qwen also withheld the dataset name for 2004.02363. The non-Apple
paths abstained on 2002.08902 rather than returning the reference answer.

These are text questions with paragraph IDs, not a test of scan quality,
PDF page offsets or layout. P1 remains separate.

## Desktop regression

Apple with verification and verification without a generator each passed
8/8 sourced positives and 8/8 negative controls. The isolated Writer tests
passed, including 300 pages, PDF secondary clicks, the review menu, tracked
changes, equations, Zotero fixtures and offline PDF output. No live Word
or Zotero session was exercised.

Apple, Llama and Qwen retained 10, 7 and 8 of 10 synthetic proofreading
targets and all five protected citation markers. Unchanged/restored counts
on 16 abstract pairs were 11/11, 12/5 and 16/15 respectively. The BYO
fixture passed import, generation, duplicate/invalid rejection and removal,
but did not name the requested city. This is a connectivity test only.

The separate Research Pro app in `.build/Apple-first/Revision-4/` passed
the pinned model check, ad-hoc signature verification and network-denied
WebKit tests. No installation, notarization, model swap or DMG rebuild.

## Reproduction

Use the build 28 offline assets and saved revision 3b runs. From
`desktop/macos`, repeat the first two commands with `original`, `blind`
and `holdout`. Each revision 4 run is full, not an incremental replay.

    PAPER_SET=holdout PAPER_RUN=revision4 bash Writer/compare.sh papers verifier apple llama qwen
    PAPER_SET=holdout node Writer/papers.mjs revision4-verifier revision4-apple revision4-llama revision4-qwen
    bash build.sh
    bash Writer/test.sh
    bash Writer/compare.sh apple
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict
    bash Writer/compare.sh papers edits-apple edits-llama edits-qwen byo
    node Writer/test-image.mjs Research-Pro --build28 --compare
    bash Writer/package-offline.sh Research-Pro --candidate
