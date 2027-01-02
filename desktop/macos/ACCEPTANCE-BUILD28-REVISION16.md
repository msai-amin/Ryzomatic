# Apple-first build 28: revision 16

**Test candidate only. Release blocked.** More annotated passages were
retrieved, but there were no additional verified answers. P1 remains
independent.

## Apple academic results

A verified answer requires explicit correct polarity and a citation to
an annotated paragraph. A quotation or a retrieved paragraph alone does
not count. All cohorts below were run in full.

| Questions | Reference retrieved, 15 to 16 | Quoted | Reference cited | Verified |
| --- | ---: | ---: | ---: | ---: |
| Earlier yes (70) | 56 to 62 | 23 | 5 | 3 |
| Earlier no (66) | 48 to 52 | 19 | 5 | 0 |
| Earlier answerable total (136) | 104 to 114 | 42 | 10 | 3 |
| Fresh yes (8) | 5 to 6 | 3 | 1 | 0 |
| Fresh no (8) | 7 to 7 | 3 | 1 | 0 |
| Fresh total (16) | 12 to 13 | 6 | 2 | 0 |

The earlier 22 unsupported questions kept four unsupported quotes and
no explicit verdicts. They remain failures. No previous quotation text,
source page or polarity changed. Primary retrieval and original candidate
order were preserved. Semantic search added 315 passages to 1,391 across
158 prior questions, and 36 to 156 on the 16 fresh papers. The 10 prior
recoveries were independent (3), sensitivity (2), trace (3) and clauses (2).

The fresh QASPER sample used eight yes and eight no items from different
papers. Earlier document IDs, normalized titles and questions were excluded,
including the previous syntax diagnostic. The input and annotation hashes
were fixed before running revision 15, then the candidate was frozen before
scoring the holdout. Existing labels can be single annotations. This was
article-text validation, not independent human re-adjudication or PDF OCR.
There were no fresh unanswerables. After this sample the current selection
rules leave 14 unused negative papers and no eligible unsupported items.

On fresh papers the furthest annotated passage stopped at attribution (8),
question parsing (5) or retrieval (3). The extra annotated paragraph discusses
varying n-gram filter width, not unambiguously input sequence length. Its
retrieval should not be interpreted as proof of the requested experiment.
One non-reference passage reached entailment 0.705 and was rejected.
The polar acceptance checks failed. Next, audit subject and measurement
identity in context, and obtain independent negative and unsupported cases
before claiming refusal improvements.

## Implementation

- Preserved the original lexical supplements and appended at most three
  additional passages within the ten-supplement screening limit. The native
  app and paper harness share the same search path: Apple sentence vectors
  when available, a separate concept shortlist, then the bundled cross-encoder.
  Associations used in search cannot authorize an answer. Source text, page
  boundaries, scan status and offsets remain intact.
- Added role checks for predicate paraphrases, nominal events, properties
  of evaluated objects and tool-purpose complements. A specific denial
  cannot disprove a more general use. A plan is not evidence of completion.
- No changes to terminal refusals, conflict checks or inference cutoffs.
  Yes requires entailment >= 0.90 and contradiction <= 0.10. No requires
  local negation, contradiction >= 0.70 and entailment <= 0.30.

## Regression and packaging

- Apple and verifier-only runs passed 120/120 attribution controls (29 new),
  semantic retrieval with original source metadata and bounded page scope,
  13 semantic contrasts, 12 premise checks, 8/8 exact answers with sources
  and 8/8 abstentions. Apple embeddings were available on the test machine.
- Of the 294-question regression suite, 35 affected questions reran per
  path and 259 unchanged rows were reused per path. Apple, verifier,
  Llama and Qwen retained prior exact answers, citations and coverage
  without new false accepts. Cross-domain abstracts retained 18/18 exact
  answers and 18/18 refusals per path.
- Existing blockers: one Apple provider decline on holdout; one focused
  and three premise false accepts per path; one full and one reserved
  false accept on Qwen. These acceptance gates remain nonzero.
- Native build, Writer/test.sh, staged offline WebKit checks, pinned
  verifier model checks and strict signature verification passed. Local
  ad-hoc signed Research Pro candidate in .build/Apple-first/Revision-16.
  No release or DMG was published.

## Reproduction

Use desktop/macos and matching source revisions with the archived data,
local models and clean output paths. Preserve first runs. PAPER_RUN labels
results and selects baselines, not the executable's verification logic.

- Prepare with `PAPER_SET=semantic node Writer/polar-evidence.mjs`.
  The baseline used revision 15 with the new sample loader only.
- Run `PAPER_SET=semantic PAPER_RUN=revision16 bash Writer/compare.sh papers apple`.
  Repeat for polar-development and semantic-development.
- Score with `PAPER_SET=semantic node Writer/polar-evidence.mjs revision15-apple revision16-apple`.
  Repeat for polar, independent, confirm, transfer, sensitivity, trace,
  alignment, clauses and complements.
- Run `PAPER_SET=evidence-regression PAPER_RUN=revision16 bash Writer/compare.sh papers verifier llama qwen apple`
  then use papers.mjs and cross-domain.mjs for the four paths.
