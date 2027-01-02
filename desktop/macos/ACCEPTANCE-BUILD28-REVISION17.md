# Apple-first build 28: revision 17

**Test candidate only. Release blocked.** One additional grounded answer on
earlier papers, no gain on the independent holdout. No verified negative
answer in either paper cohort. P1 was not changed.

## Apple paper results

A grounded verdict requires the correct explicit yes/no label and a cited
reference paragraph. For the new set, at least two annotators must have
identified that paragraph. Retrieval and quotations alone do not count.

| Cohort | Reference retrieved | Quoted | Reference cited | Grounded, 16 to 17 |
| --- | ---: | ---: | ---: | ---: |
| Earlier yes (78) | 68 | 26 | 6 | 3 to 4 |
| Earlier no (74) | 59 | 22 | 6 | 0 to 0 |
| Earlier answerable (152) | 127 | 48 | 12 | 3 to 4 |
| Fresh yes (8) | 7 | 3 | 2 | 1 to 1 |
| Fresh no (8) | 3 | 0 | 0 | 0 to 0 |
| Fresh total (16) | 10 | 3 | 2 | 1 to 1 |

All 174 earlier questions reran, including 22 unsupported cases. Four
unsupported quotes remain; none acquired an explicit verdict. No earlier
quote, citation or verified polarity was lost or changed. The only new
verdict was in the semantic development cohort (1711.10124, paragraph
index 175). The statement identifies both the software and corpus as part
of the same open-source project for research. It establishes availability,
not unrestricted use. The previously cited passage was retained.

## Independent holdout

The context cohort used 16 previously unused QASPER test papers with 39
existing annotations, not single-worker labels or new adjudication. Two
or three distinct worker IDs per question, different from the question
writer, agreed unanimously on the polarity. Each question had at least
one body paragraph cited by two or more workers (32 such paragraphs total).
Document IDs, normalized titles and questions were excluded against earlier
samples. Inputs and references were hash-pinned before running revision 16;
the candidate was frozen before inspecting results. Labels and worker IDs
were excluded from model inputs. This tests article text, not OCR, and
does not establish disjointness from a model's pretraining data.

Both revisions produced two correct affirmative verdicts. In 1909.00369
the citation matched the agreed paragraph (8). In 1707.02892 the model
cited the authors' comparison statement (58) rather than the agreed
paragraph (45). That counts as a strict miss; the reference was not edited.

Furthest stage per fresh question at an agreed paragraph: selected 1,
attribution 8, retrieval miss 6, question parsing 1. Five of the six
retrieval misses were negative questions. At agreed paragraphs the
attribution diagnostics counted 38 missing-term and 6 scope rejections
of individual windows. The controlled measurement results do not establish
a fresh-paper improvement. Prioritize retrieval for negative questions
and independent review of alternative supporting paragraphs next.

## Implementation and checks

- For adjacent references, require a single named antecedent. Check the
  object type for demonstratives and retain both original sentences for
  citation. Score the resolved statement once, as in revision 16. Do not
  bridge passages or newlines. Check jointly attributed releases for both
  requested materials and access restrictions.
- Bind supported measurement claims to owner, reporting or measurement
  verb, metric, averaging convention, value, units and evaluation condition.
  Do not silently convert scales or treat different scores as a denial.
  Existing gates remain: yes requires entailment >= 0.90 and contradiction
  <= 0.10; no requires local negation, contradiction >= 0.70 and entailment
  <= 0.30. Retrieval was unchanged; paired runs checked ordered pools.
- Apple and verifier-only: 176/176 attribution controls each (56 new),
  13 semantic contrasts, 12 premise checks, semantic search provenance,
  8/8 exact answers with sources and 8/8 refusals on paired controls.
- The 294-question suite reran all 35 affected rows per path and reused
  259 unaffected rows per path. Apple, verifier, Llama and Qwen lost no
  exact answers, citations or coverage, with no new false accepts. The
  cross-domain subset kept 18/18 exact answers and 18/18 refusals each.
- Nonzero gates remain: the academic verdict checks, one Apple holdout
  provider decline, one focused and three premise false accepts per path,
  plus one full and one reserved false accept on Qwen.
- Native build, Writer/test.sh, staged offline WebKit tests, pinned model
  checks and strict signature verification passed. Ad-hoc signed Research
  Pro test app in .build/Apple-first/Revision-17. No DMG or public release.

## Reproduction

Use desktop/macos with the local data and models. Match the source revision
and keep first-run files intact. PAPER_RUN labels results, not runtime code.

- Prepare with `PAPER_SET=context node Writer/polar-evidence.mjs`.
  The baseline uses revision 16 with only the new sample loader.
- Run `PAPER_SET=context PAPER_RUN=revision17 bash Writer/compare.sh papers apple`
  on clean paths, then repeat with polar-development, alignment-development
  and context-development.
- Score with `PAPER_SET=context node Writer/polar-evidence.mjs revision16-apple revision17-apple`.
  Repeat for polar, independent, confirm, transfer, sensitivity, trace,
  alignment, clauses, complements and semantic.
- Run `PAPER_SET=evidence-regression PAPER_RUN=revision17 bash Writer/compare.sh papers verifier llama qwen apple`
  and use papers.mjs and cross-domain.mjs on the four paths.
