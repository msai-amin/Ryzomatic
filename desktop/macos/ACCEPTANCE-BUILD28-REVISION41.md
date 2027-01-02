# Apple-first build 28: M7 revision 41

**Hold.** Apple retained the previous full-text comparison and verified
one more on development material (1 to 2 of 162). Neither Apple nor
verifier-only verified a comparison on the 23 new papers. No causal
verdict was issued. Zero fresh verified answers is not a precision win.
P1 and the independent research engines were not modified.

## Implementation

- Verification.swift: resolve explicitly headed treatment groups, whole
  initialisms in definition lists and named primary/secondary endpoints.
  Reject ambiguous expansions or assignments. For a procedure-qualified
  treatment name, require both requested names as distinct list items
  and independent arm headings. Keep the source spans, document digest
  and page scope; no cross-document definitions.
- Bind active comparative wording to its event and measured object.
  A compatible trailing test may accompany an explicit direction; a
  p-value alone does not establish significance or direction. Keep the
  original sentence, including its test, for scoring and citation.
- Keep interval bounds and time relation, distinguish derived measures
  from an analyte, and retain printed increases/decreases for explicit
  baseline-to-visit percentage changes. Require repeated arm labels,
  scales and ordering to agree before showing estimates. In separate
  clauses with a null finding on a different endpoint and a fully
  labelled second contrast, retain the second pair for review only.
- No changes to the answer gates. Positive: entailment >= 0.90 and
  contradiction <= 0.10. Negative: explicit local negation,
  contradiction >= 0.70 and entailment <= 0.30. A rejected source is
  not reopened by a definition, and review records do not vote.
- Writer/ei-evidence.rb now checks the earlier comparison, page, offset,
  quotation and answer span even when no binary verdict exists. Confirmed
  by shifting a citation one character in memory: the check rejected it.

## Previously evaluated papers

Apple re-evaluation used the same article questions and reference spans.

| Set | Complete references in review | Verified, prior to current |
| --- | ---: | ---: |
| EI screen | 7/36 | 0 to 0 |
| EI structure | 11/39 | 1 to 1 |
| EI records | 11/34 | 0 to 0 |
| EI cohort | 11/31 | 0 to 0 |
| EI prospective | 10/22 | 0 to 1 |

- PMC2409349: retained direction and exact citation of the previously
  verified null comparison. Structure scorer passes.
- PMC5799986: both paths verified the same annotated lower result, with
  the evidence at paragraph index 7 linked to 5, 19 and 20. Apple
  entailment for raw, resolved and joint evidence: 0.987, 0.985 and
  0.978. This is a reported group difference, not a causal assertion.
- PMC5633094: both paths recovered INP 9.4 +/- 6.47 days and EIMT
  3.5 +/- 1.6 days, with the correct reported test for total weaning
  time. Literal source at index 108, definitions at 83 and 3. Not a
  verified comparison. The numbers were checked against the paper;
  Evidence Inference supplies direction and rationale, not numeric gold.
- No previous review anchors, result-definition pairs, cohort or
  reconstruction records were lost. Six new result-definition links.
  No changes to prior binary verdicts, provider declines, or retrieval
  locations. The six development rationales, 22 field checks and two
  cohort audits passed. The three sets with zero verified comparisons
  still fail their scorers. Score the current prospective run alone:
  scoring both tags also reports the baseline's zero-publication failure.

## Fresh full texts

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations)
ev2 test: take 25 of 35 previously unfetched eligible IDs, in order
of SHA256("attribution41:" + PMCID). The existing overlap, location
and agreement filters retained 23 distinct new EI articles. No prior
CT sentence's first 60 normalized characters occurred in these texts.
22 questions have two valid annotations; one has a single valid
annotation. The references have 13 null, seven lower and three higher
labels. Frozen before implementation and before viewing the outcomes:

- Inputs: 631eb63b59e68eeeabe11fe85d37cdf8fbf39b03fd2cda48f44a88feeee38ba1
- Labels: a3a0993ff329d94d89299b44e60857cf8818b1142a452c65d9deb7ae25e185c1

Both versions and both paths: 22/23 complete passages retrieved,
11/23 passed screening, 4/23 yielded a candidate on the reference
passage, 0/23 verified, 7/23 complete references available for review.
No provider refusals. Both current scorers exit 1. The main losses
precede inference scoring; reducing the final confidence threshold
would not recover them.

| PMCID | Post-run observation, not a replacement label |
| --- | --- |
| 1705528 | Missing reference is a flattened, unlabeled numeric sequence. |
| 2699720 | A shared one-year change refers to both groups collectively. |
| 4733100 | Six- and twelve-month odds appear together with different statistical qualifications. |
| 4745915 | A compound marker endpoint and a collective group reference require explicit attribution. |
| 4771973 | Weight change is stated for one treatment with an unnamed between-group contrast. |

These articles are now development data. Next, test unique two-arm
allocation links for collective references and separate visit-specific
tests on an independently selected set. Do not infer missing table labels.

## Regression checks

- Both Apple and verifier control suites passed: 8/8 sourced answers,
  8/8 required refusals, 275 existing attribution checks and the new
  definition, timing, repeated-arm and distinct-endpoint controls.
- 136 direct and reversed questions: zero Apple refusal disagreements;
  six consistent declines. Apple retained 47 direct measurement records
  and verifier-only 49. All 94 and 98 records respectively across the
  two orders retained their fields, quotes, locations and answer spans.
- RCT-ART raw exact: 19/42 and 12/25 on both paths. CT raw exact:
  5/36, 2/23 and 3/10 Apple, 5/36, 2/23 and 4/10 verifier-only.
  CT source audit: 6/36, 5/23, 4/10 Apple; 7/36, 5/23, 5/10 verifier.
  Unchanged failures: RCT-ART held square-exponent span and CT unsigned
  point annotations. Source checks do not replace raw scores.
- Archived attribution replay: 3,355 passages, 232 articles. Apple
  window replay: zero changes on 80 questions and 451 contexts.
  Archived attribution is not fresh inference. The archive replay began
  before the final review-only interval/contrast adjustments; the earlier
  structure and first paired runs began before the separate-null review
  adjustment. Both controls, the affected 22 papers and the fresh sample
  ran on the final runtime.
- Native Writer and network-disabled WebKit tests, offline asset check,
  ARM64 binary and strict ad-hoc signature passed. Local candidate:
  .build/Apple-first/Revision-41/Ryzomatic Research Pro.app.
  No DMGs, notarization, release promotion or push.

## Reproduction

Use revision 40's pinned evaluation assets. Place the files listed by
--files from annotations/txt_files at the pinned commit in
Writer/evaluation prefixed with ei-. Run from desktop/macos. Use unused
output tags for reruns. The comparison commands below name stored runs.

```sh
PAPER_SET=ei-attribution ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-attribution ruby Writer/ei-evidence.rb
PAPER_SET=ei-attribution PAPER_RUN=revision41 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-attribution ruby Writer/ei-evidence.rb revision401-apple revision41-apple
PAPER_SET=ei-attribution ruby Writer/ei-evidence.rb revision401-verifier revision41-verifier
PAPER_SET=ei-prospective ruby Writer/ei-evidence.rb revision41-apple revision41-verifier
PAPER_SET=ei-structure AUDIT_COHORT=1 ruby Writer/ei-evidence.rb revision401-apple revision41-apple
ruby Writer/order-audit.rb revision40 revision41
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

Repeat earlier sets with revision41 using revision 40's instructions.
Verification.swift SHA-256:
dd7deded124b0806d12b244ec491223bef8b5bbab71422af4d5c705fd6191aae.
Academic.swift unchanged:
b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d.
