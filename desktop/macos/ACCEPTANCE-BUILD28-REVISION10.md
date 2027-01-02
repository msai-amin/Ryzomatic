# Apple-first build 28: revision 10

**Test only. Release blocked.** Two earlier Apple false accepts were fixed
and two literal answers recovered. The fresh sets still fail. All scoring is
for strict Pro paths, not raw model drafts. No P1 changes.

## Changes

Recognized yes/no questions now check the local comparator and use the
bundled scientific verifier on a declarative claim. A contradiction needs
explicit negative evidence in the returned span. A mention alone does not
establish use. These are bounded language patterns, not general semantic
parsing. Unrecognized predicates can still pass the prior checks.

Two boundary rules preserve the cited start and require literal evidence:
retain the layer type and unit after a layer count; remove a trailing role
label from an explicitly extracted feature list. No retrieval changes.

## Paired regression

Compared with [revision 9](ACCEPTANCE-BUILD28-REVISION9.md), Apple:

| Set | Exact before / after | False accepts before / after |
| --- | --- | --- |
| Original five sets | 57 to 57 of 96 | 0 to 0 of 74 |
| Development full | 0 to 0 of 12 | 0 to 0 of 12 |
| Development focused | 0 to 1 of 8 | 1 to 1 of 8 |
| Previously reserved | 2 to 3 of 12 | 2 to 0 of 12 |
| Cross-domain abstracts | 18 to 18 of 18 | 0 to 0 of 18 |
| New premise sample | 0 to 0 of 12 | 4 to 3 of 12 |

The old comparison cited an LSTM rather than the requested Transformer
(1910.10324). Practicality did not establish decidability (2002.02492).
The recovered references were the feature list (1909.00338) and the typed
layer count (1808.03894). The disputed private corpus remains a scored
false accept. The previous Apple provider block was carried forward.

27 of 270 earlier questions were rerun per path (21 QASPER, 6 abstracts);
243 unchanged rows were reused. All four paths retained previous exact
answers, exact citations, positive coverage and retrieval pools, with no
new false accepts. Qwen still accepted 1903.00172 and 1909.04625.

## Fresh full-text sets

The first set used 24 distinct QASPER training-split papers with no prior
document, title or question overlap. Article text, not PDF geometry, was
tested. Input and label hashes were frozen before running revision 9 and
10 on all four paths. Single annotations were permitted. No tuning after
the new outputs. The cohort is enriched for unanswerable polar questions,
not representative of the whole library.

- Seven of 12 extractive references were retrieved, five in primary search.
  Verifier, Apple, Llama and Qwen returned 6, 7, 6 and 8 positive answers
  respectively, but all scored 0/12 exact in both revisions.
- All four accepted 3/12 unsupported premises. Only Apple improved, rejecting
  an inference about a specific implementation from related work (2004.04435).
  Remaining errors: information content vs privacy concerns (1908.06606),
  context mismatch vs word affect (1805.07966), and WebView availability
  vs app availability (1610.04377).

An additional Apple-only sensitivity test used 16 different papers, eight
annotated yes and eight no, with annotated body paragraphs. No paired
baseline. Apple retrieved annotated paragraphs for 3/8 per class, returned
4/8 and 1/8 answers respectively and cited **0/16** annotated paragraphs.
This is paragraph agreement, not polarity accuracy: an alternate passage
can support the same answer. For instance, 1910.10408 explicitly reports
a human evaluation, while the answer to 1907.04380 does not establish
causation. Review alternative evidence independently before relabeling.
The next priorities are subject attribution, evidence retrieval and checking
the predicate before accepting an implied yes or no.

## Tests and reproduction

Apple and verifier controls passed 12 polar, 13 semantic, 17 boundary,
12 answer-type and 14 numeric tests plus 8/8 cited answers and 8/8 correct
abstentions each. Native build, Writer/test.sh and git diff --check passed.

From desktop/macos with the archived revision 9 fixtures and local assets:

- Prepare with `PAPER_SET=premise node Writer/papers.mjs` and
  `node Writer/polar-evidence.mjs`. The premise baseline requires revision 9
  inference with the added sample loader.
- On clean results paths run `PAPER_SET=premise PAPER_RUN=revision10 bash Writer/compare.sh papers verifier apple llama qwen`.
  Repeat with premise-regression for incremental checks, then polar with apple only.
- Score with `PAPER_SET=premise node Writer/papers.mjs revision10-verifier revision10-apple revision10-llama revision10-qwen`
  and repeat per earlier set, using Writer/cross-domain.mjs for cross.
  Use `node Writer/polar-evidence.mjs revision10-apple` for citation agreement.
  Nonzero strict gates are expected for holdout, full, focused, reserved and premise.
