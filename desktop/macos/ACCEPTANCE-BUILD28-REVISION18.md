# Apple-first build 28: revision 18

**Test candidate only. Release blocked.** Retrieval improved on earlier
negative questions. An independently checked alternative citation now
matches the previously disputed reference. No new verified yes/no verdicts.
P1 is unchanged.

## Apple paper results

Retrieval means at least one annotated paragraph was in the candidate pool.
Grounded means a correct explicit verdict plus a matching primary citation.
Neither a quotation nor an additional citation changes this primary score.

| Earlier questions | Retrieved, 17 to 18 | Quoted | Correct explicit verdict | Grounded |
| --- | ---: | ---: | ---: | ---: |
| Yes (86) | 75 to 76 | 29 | 6 | 5 |
| No (82) | 62 to 66 | 22 | 0 | 0 |
| Answerable (168) | 137 to 142 | 51 | 6 | 5 |

All 190 earlier questions ran in full, including 22 unsupported items.
The latter kept four unsupported quotes and no explicit verdicts. An
additional 268 candidates followed the original 2,085 without reordering
them. Every original quote, primary citation and verdict was preserved.
In the previous context holdout, negative retrieval improved from 3/8
to 5/8. Describing an alternative procedure or a lower result does not
necessarily establish an explicit denial for the requested subject.

Two additional citations passed separate checks in the earlier cohorts.
In 1707.02892 the original paragraph index 58 remains primary (entailment
0.966); index 45, the paragraph agreed on by the annotators, now appears
as additional support (0.964). With secondary evidence included, 6/6
explicit answers now have a reference match versus 5/6 before. The strict
primary-only count stays 5. The other case, 1711.10124, already matched
the primary reference. Two passages in one paper are not independent studies.

## Fresh validation

Sixteen additional QASPER papers, eight yes and eight no, with 35 existing
annotations. Each question had unanimous polarity from two or three distinct
annotators other than the question writer. Prior document IDs, normalized
titles and questions were excluded. Selection and reference hashes were
pinned before baseline inference, and the candidate was frozen before
scoring. These are article-text tests, not new human adjudication or OCR.

| Cohort | Retrieval, 17 to 18 | Quoted | Verified verdicts |
| --- | ---: | ---: | ---: |
| Shared paragraph, 3 yes and 3 no | 6 to 6 | 0 | 0 to 0 |
| Different paragraphs, 5 yes and 5 no | 10 to 10 | 4 | 0 to 0 |

The second cohort is a diagnostic: at least two workers cited body text,
but no body paragraph was shared. Its retrieval measure accepts any
worker-cited paragraph, not a consensus reference. No primary or additional
verified answer was recovered in either group. The 22 added candidates
did not increase fresh reference coverage. At annotated paragraphs, four
shared and six divergent cases stopped at attribution, two shared and
four divergent cases at question parsing. No fresh unsupported cases.
Next prioritize attribution and parsing with explicit negative evidence;
do not treat missing information as a negative verdict.

## Implementation and checks

- Append up to three counterevidence passages using topical denials,
  comparative results, annotation methods and inclusion constraints.
  Search hints never establish polarity. The verifier screens all passages
  in batches of ten with the original page, book and literal anchors.
- Additional citations must independently pass attribution, relation,
  literal anchoring, direction and inference checks. Keep up to two
  distinct supporting pages in the same book and version; exclude exact
  repeat spans. Contradiction vetoes the verdict and supporting citations.
  Review suggestions are not verified support. Additional citations are
  inspectable and persisted separately from the primary source.
- Thresholds unchanged: affirmative entailment >= 0.90 and contradiction
  <= 0.10; denial requires local negation, contradiction >= 0.70 and
  entailment <= 0.30.
- Apple and verifier-only runs passed 183 attribution controls, late
  denial and conflict checks, negative search, provenance, duplicate and
  cross-document exclusion, persistence, 8/8 exact sourced answers and
  8/8 refusals on paired controls.
- Of 294 regression questions, 35 affected rows reran per path and 259
  unaffected rows were reused. No lost exact answers, coverage, citations
  or new false accepts across Apple, verifier, Llama and Qwen. Cross-domain
  abstracts stayed at 18/18 exact and 18/18 refusals per path.
- Gates still fail: academic verdict coverage, one Apple holdout provider
  decline, one focused and three premise false accepts per path, and one
  full and one reserved false accept on Qwen.
- Native build, Writer/test.sh, offline WebKit smoke checks, pinned-model
  checks and strict signature verification passed. Local ad-hoc signed
  Research Pro app in .build/Apple-first/Revision-18. No release or DMG.

## Reproduction

Use desktop/macos, matching source revisions, archived inputs and clean
output paths. PAPER_RUN labels the results; it does not switch runtime code.

- Prepare with `PAPER_SET=denial node Writer/polar-evidence.mjs` and repeat
  with divergent. The baseline used revision 17 with the new loaders only.
- Run `PAPER_SET=denial-validation PAPER_RUN=revision18 bash Writer/compare.sh papers apple`
  and repeat with polar-development, alignment-development and denial-development.
- Score with `PAPER_SET=denial node Writer/polar-evidence.mjs revision17-apple revision18-apple`.
  Repeat for divergent, polar, independent, confirm, transfer, sensitivity,
  trace, alignment, clauses, complements, semantic and context.
- Run `PAPER_SET=evidence-regression PAPER_RUN=revision18 bash Writer/compare.sh papers verifier llama qwen apple`
  and the papers.mjs and cross-domain.mjs scorers on all four paths.
