# Apple-first build 28: M7, revision 39

**Release gate not passed.** Refusals agreed across 136 treatment-order
pairs. The ten fresh articles showed no extraction improvement. The
140 full-text comparisons still produced no verified answers. P1 and
the independent research models were not changed.

## Attribution and conversion

- Verification.swift: separate independently labelled endpoint clauses
  at top-level separators. Require both arms within each clause; never
  inherit a result from the neighboring endpoint. Keep the full sentence
  and its original source offsets. A duplicate, even a malformed one,
  is a conflict unless an explicit different phase, visit or analysis
  distinguishes it.
- Visit-specific reviews can distinguish labelled LOCF, observed cases,
  ITT and per-protocol analyses. Match the requested analysis at the
  visit, retain its printed spelling, and do not merge estimates across
  analyses. Also handle signed baseline-to-endpoint changes and a
  between-group difference followed by its own confidence interval.
- Verify paired, explicitly printed equivalents for mass, glucose and
  HbA1c. Require a common unit order for the two arms, compatible analyte,
  signs, delimiters, and overlapping rounding intervals at the displayed
  precision. Return a literal value in the requested unit; never create a
  quotation by calculating a number absent from the paper. This is not
  a general converter for unreported units.
- Glucose uses the [NIDDK conversion table](https://www.niddk.nih.gov/-/media/Files/Strategic-Plans/Diabetes-in-America-3rd-Edition/DIA_Conversions.pdf#page=2).
  Absolute HbA1c follows the [NGSP/IFCC equation](https://ngsp.org/ifcc.asp).
  Its intercept cancels for absolute changes; relative percent changes
  are ineligible for this conversion. Review records do not vote.
  Positive thresholds remain entailment >= 0.90 and contradiction <= 0.10;
  negative thresholds remain contradiction >= 0.70, entailment <= 0.30
  and explicit local negation.

## Apple consistency

Academic.swift: for strict native "Did A affect X compared with B?"
drafts, first run the original question. Stop on a decline. Only for
a batch where every visible passage grounds all three roles, check
the opposite arm order for a veto. Never use the mirror answer, never
retry a decline and never switch providers. This adds up to one native
call per eligible batch. Directional and compound questions and the
non-native research engines do not receive the extra check.

An intermediate implementation applied the probe even to incomplete
passages. That added two full-text declines and lost a review reference
for PMC3439673. Requiring role coverage restored the reference and
both original decisions on retest. Original Apple refusals remain
terminal on incomplete evidence too.

Writer/order-audit.rb: on the 126 prior questions with both baseline
orders, Apple decline disagreements fell from four to zero. The ten
new questions also had zero disagreements, for 0/136 overall. Six
pairs were consistently declined. No prior direct-order measurements
were lost and no prior veto was bypassed. One reverse-only review
(PMID 24205943) is now withheld in both orders. This is a coverage
cost, not a newly correct answer. The observation is limited to the
tested inputs and does not guarantee symmetry across different pools.

## Results

[CT-Corpus](https://github.com/ag-sc/CT-Corpus/tree/b1d9fcfc86ca028b6b0d6637619b07c3b1789d09/Data)
glaucoma: 17 eligible articles after prior-input and schema exclusions.
Seven overlapped results from the raw [RCT-ART archive](https://github.com/jetsunwhitton/RCT-ART/tree/b927d688778e82b49429e707bf02da42eb59f9d1/datasets/3_gold_corpus/domains)
and were excluded by checking normalized result prefixes and suffixes
against the tokenized abstracts. The ten remaining titles were distinct;
a supplementary normalized title-prefix and result-text check found
no earlier local matches. Inputs, labels, sign audit and RCT-ART file
were hash-pinned before runtime changes. The revision 38 baseline was
captured before editing the parser. The corrected Apple run repeats
the same frozen ten; it is not another independent sample.

| Two-arm records | Revision 38 Apple / verifier | Revision 39 Apple / verifier |
| --- | ---: | ---: |
| Fresh glaucoma, exact points | 1/10, 2/10 | 1/10, 2/10 |
| Diabetes 36, raw annotations | 4/36, 4/36 | 5/36, 5/36 |
| Diabetes 36, source signs | 5/36, 6/36 | 6/36, 7/36 |
| Diabetes 23, raw annotations | 2/23, 2/23 | 2/23, 2/23 |
| Diabetes 23, source signs | 3/23, 3/23 | 5/23, 5/23 |
| RCT-ART 42, complete spans | 19/42, 19/42 | 19/42, 19/42 |
| RCT-ART 25, complete spans | 12/25, 12/25 | 12/25, 12/25 |

- The fresh test used real sentences with supplied treatment and endpoint
  names, not end-to-end article retrieval. All returned arm points
  matched. Apple declined one article that verifier-only extracted.
  Misses included from/to trajectories, subgroup restrictions, and
  absolute pressure changes alongside relative percentages. This sample
  does not independently establish conversion or analysis accuracy.
- Development gains: symptomatic versus severe events (23628617),
  a change from baseline to endpoint (20920045), and 24-week changes
  with a separate reported difference (28093853). The latter two
  retained minus signs omitted from the point annotations. The raw
  scorer still exits 1 for sign mismatches; the supplementary source
  audit does not replace it. RCT-ART 25 still exits 1 for the earlier
  J/cm square-exponent span disagreement (12900807).
- Both paths passed 19 new controls in both arm orders and 27 unsafe
  cases. Native controls also checked first-decline termination,
  mirror isolation, incomplete batches and provider vetoes. Prior
  measurement, reconstruction, cohort and 275 attribution checks
  passed; 8/8 sourced controls and 8/8 required refusals passed.
- Apple full text: all prior source locations, links, reconstruction
  records, provider decisions and verdicts retained. Complete review
  references 7/36, 11/39, 11/34, 11/31. Six rationales, 22 fields and
  both cohort audits passed. All four scoring runs exit 1 for zero
  verified comparisons. No changes on the 80-question, 451-context
  Apple window replay or archived attribution replay of 3,355 passages
  in 232 articles. Archived replay was not new inference.
- Native Writer suite, offline WebKit, pinned research assets, ARM64
  executable and strict ad-hoc signature passed. Local test app:
  .build/Apple-first/Revision-39/Ryzomatic Research Pro.app.
  No release DMGs, notarization or promotion.

## Reproduction

Use revision 38's archives, ct-corpus37.zip, rctart-glaucoma.jsonl
and the previous paper inputs. The final Apple tag is revision391.
Verifier-only used revision39 (unchanged by the native-only scoping
correction); revision39 Apple is the rejected intermediate build.
Use unused tags for reruns. Run the original order before its reverse.

```sh
PAPER_SET=ctro-gl ruby Writer/ctro.rb
PAPER_SET=ctro-gl PAPER_RUN=revision391 bash Writer/compare.sh papers apple
PAPER_SET=ctro-gl-reversed ruby Writer/ctro.rb
PAPER_SET=ctro-gl-reversed PAPER_RUN=revision391 bash Writer/compare.sh papers apple
PAPER_SET=ctro-gl ruby Writer/ctro.rb revision38-apple revision391-apple revision39-verifier
PAPER_SET=ctro-gl-reversed ruby Writer/ctro.rb revision391-apple revision39-verifier
ruby Writer/order-audit.rb revision38 revision391
bash Writer/compare.sh apple-strict
bash Writer/compare.sh verifier
```

Repeat revision 38's earlier sets, EI audits, replay and build commands
with the tags above. SHA-256 of the corrected runtime files:

- Verification.swift: 80ce56951c0f5898c9018131bf99923d8b36bb0185855451476ae7d5e176d5dd
- Academic.swift: b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
