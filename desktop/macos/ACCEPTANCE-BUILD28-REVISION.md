# Apple-first build 28: research revision 2

Follow-up: [revision 3 regression checks and offline candidate](ACCEPTANCE-BUILD28-REVISION3.md).

**Local test candidate, not a release.** The Qwen regression and the
original strict false accepts are fixed. Retrieval recovered every missing
reference in the original sample. Most of those answers were not returned
exactly. All four strict paths still made one shared error on the final
blind sample. Do not promote this as general scientific validation.

## Original 64 papers

The [baseline](ACCEPTANCE-BUILD28.md) used 32 answerable questions and 32
unanswerable questions on distinct QASPER papers. The original top-three
passage IDs are unchanged for every question. A second search for relevant
study details contributes up to seven further paragraphs. The original
top three contain 20 references; the expanded pool contains 32. This is
**not** 32/32 at the original cutoff, nor 32 correct answers. Pool recall
is scored for all questions. Strict answering retries only for an eligible
insufficient finding, never to replace an accepted answer or override an
ambiguous citation, contradiction or failed relationship check.

| Strict 3.0 Preview | Exact /32, before to after | Answered /32 | False accepts /32 |
| --- | ---: | ---: | ---: |
| Pro verifier only | 7 to 9 | 13 to 19 | 3 to 0 |
| Apple | 7 to 11 | 14 to 23 | 5 to 0 |
| Llama 3.2 1B | 7 to 9 | 14 to 20 | 3 to 0 |
| Qwen 3 8B | 8 to 11 | 15 to 23 | 3 to 0 |

No lost baseline exact matches, changed sources for baseline exact matches,
unanchored returned spans or model errors. These numbers are conditional on
strict verification; the unverified draft paths still had 12, 1 and 4 false
accepts respectively. Do not substitute drafts for verified answers.

Of the 12 previously unreachable references, all strict paths now match
1901.03253 and 1804.05253. Apple and Qwen also match 1802.09059. One of
these is only a dataset placeholder (BIBREF9), not a usable publication
link. The remaining nine for Apple and Qwen are 1803.09000, 1906.04287,
1806.07042, 1809.03391, 1801.05617, 1802.02614, 1811.01183, 1911.10742
and 1912.08084. Inspect span boundaries and alternatives before changing
evidence requirements. A missing exact match is not always a wrong answer.

## Additional papers

Hash-pinned document-disjoint samples from the same archive, excluding
the original 64 papers and 16 proofreading papers. No labels are passed
to the Swift runner. The first extra sample informed the measurement and
comparison checks, so it is development data, not independent validation.

| Sample | Reference recall, primary to expanded | Strict exact | Strict false accepts |
| --- | ---: | ---: | ---: |
| Development, 32 | 6 to 10 of 16 | 0/16 all providers, unchanged | 0/16 all providers, down from 4 or 5 |
| Blind, 22 | 14 to 14 of 16 | Apple and Qwen 6/16; verifier and Llama 5/16 | 1/6 all paths |

One Apple system-model safety error on an answerable development item was
also present at baseline. It was not retried on a different provider or
scored as a refusal. In the blind set, 1907.01339 elicited a description
of a labeling task, not an explicit scheme. It remains a failure against
the unanimous unanswerable label. No rule was fitted to that item. The
scoring command exits nonzero for these errors. Six negative controls are
too few to infer population performance.

## Writer and packaging

Qwen's instructions now explicitly check verb agreement for text with a
protected trailing citation. The Swift request builder is shared by Writer
and the image regression. The failed subject-verb case passed with both
models. Qwen improved from 4/10 to 8/10 synthetic exact edits; Apple and
Llama retained 10/10 and 7/10. All preserved 5/5 citation markers. The
16-paper abstract rerun preserved all correction and control scores from
the baseline. The network-denied 300-page Writer, Zotero fixture, math,
formatting and PDF checks passed. Apple plus verifier and the verifier
alone both retained 8/8 exact spans and 8/8 abstentions on paired controls.

The final arm64 app is in the Revision-2 subdirectory under .build/Apple-first.
It is ad-hoc signed, not notarized or installed. The pinned verifier models,
offline WebKit and PDF checks passed. The original DMGs were used as model
sources with the updated client; they were not rewritten. No P1 extraction
changes, new scientific weights or relaxed evidence thresholds were used.

## Reproduction

Use the [original setup and files](ACCEPTANCE-BUILD28.md) plus the saved
baseline JSONL runs. The runner refuses to overwrite those baselines.
The final two changes disabled secondary lookup for yes/no questions and
removed automatic count-unit expansion. After full model runs, targeted
retests reran all 21, 9 and 6 affected questions respectively and checked
the ordered IDs before reusing unaffected rows. All timings are diagnostic.
For a new build, run the default full comparison, not the incremental one.

    bash build.sh
    bash Writer/test.sh
    bash Writer/compare.sh checks
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict
    node Writer/test-image.mjs Research-Pro --build28
    node Writer/test-image.mjs Research-Pro --build28 --compare
    node Writer/papers.mjs --edits
    bash Writer/compare.sh papers edits-apple edits-llama edits-qwen
    bash Writer/package-offline.sh Research-Pro --candidate

For each of original, holdout and blind, set PAPER_SET for both generation
and scoring. Example for a fresh full comparison:

    export PAPER_SET=original
    node Writer/papers.mjs
    bash Writer/compare.sh papers verifier apple llama qwen
    node Writer/papers.mjs candidate-verifier candidate-apple candidate-llama candidate-qwen

To score the recorded revision-2 results, substitute retest- for candidate-
in the final command. Source texts, answers and model caches remain local,
under Writer/evaluation, outside the tracked tree.
