# Apple-first build 28: revision 14

**Test candidate only. Release blocked.** Two more grounded affirmative
answers on earlier papers, no improvement on the 16 unseen papers. No
grounded negative answers on these academic samples. P1 was not changed.

## Subject and predicate alignment

The verifier now checks who acted, which action was taken and what it
affected for supported active and passive statements. For instance, using
something is not the same as being used by it. Evidence about "they" is
not evidence of what the authors did. Limited action synonyms and generic
references to the paper can match, but arbitrary entity names cannot be
fuzzy-matched. This is a bounded set of language rules, not a general
semantic parser.

Negation must belong to the matched action and agree with the scientific
verifier. Comparison direction, scope and quantifier checks remain in place.
Thresholds, terminal refusals, conflict handling and literal citation checks
were not relaxed. Unmatched arguments now appear as argumentBinding in
the attribution trace.

## Apple paper results

A grounded verdict requires explicit correct polarity and an annotated
paragraph, not just a quotation. Denominators exclude unsupported questions.

| Sample | Reference retrieved | Any quote | Reference cited | Grounded verdict |
| --- | ---: | ---: | ---: | ---: |
| Transfer + sensitivity (32), rev 13 to 14 | 28 to 28 | 11 to 11 | 4 to 4 | 1 to 1 |
| Trace (16), rev 13 to 14 | 11 to 11 | 5 to 7 | 0 to 2 | 0 to 2 |
| Fresh alignment (16), rev 13 to 14 | 14 to 14 | 5 to 5 | 1 to 1 | 0 to 0 |
| Older three cohorts (48), rev 12 to 14 | 34 to 34 | 13 to 13 | 1 to 1 | 0 to 0 |

On the 48 recent development questions, the prior comparison verdict and
all earlier quotations were retained. The new answers cite the authors'
two human evaluations (trace paragraph 25) and a proposed future extension
(trace paragraph 47). Both were checked in context. The six unsupported
transfer questions kept one quotation and no explicit verdict. The older
cohorts' 16 unsupported questions kept three quotations and no verdict.
These unsupported quotations remain failures, not successful refusals.

The fresh sample used eight yes and eight no QASPER questions. Inputs and
labels were hash-pinned before baseline inference. Selection excluded
previous document IDs, normalized titles and questions. The candidate was
frozen before reviewing fresh performance. These are existing annotations
(single annotations allowed), not new independent adjudication, physical
PDF tests or a test for training-set contamination. No fresh unsupported
questions were included.

Both revisions stopped at attribution on nine fresh questions, parsing on
five and retrieval on two, using the furthest annotated passage per question.
Across the 141 candidate passages the new trace counted 325 missing-term,
84 argument-binding and 25 scope rejections of individual windows. These
include distractors. No annotated passage reached the final decision
threshold. Lowering that threshold would not recover these examples.
Next: evaluate predicate complements and subject ownership across clauses
on development data, then use a new holdout. Do not reuse alignment as blind.

## Regression and packaging

- The 134 Apple paper rows above were run in full. Ordered candidate pools,
  prior quotation text, cited pages and verified polarity were preserved.
  The polar scorers exited nonzero because acceptance gates remain unmet.
- The 294-question suite reran all 35 affected questions per path (Apple,
  verifier, Llama, Qwen), reusing the 259 unaffected rows per path.
  No lost exact answers, lost coverage, changed citations or new unsupported
  accepts across the nine QASPER splits. Cross-domain abstracts retained
  18/18 exact and 18/18 refusals per path.
- Existing blockers: one Apple holdout provider decline; one focused and
  three premise false accepts per path; one additional full and one reserved
  false accept on Qwen. These gates still fail.
- Apple and verifier controls passed: 51 attribution, 12 premise and 13
  semantic contrasts, plus 8/8 exact and 8/8 refusals each on paired
  controls. Native build, Writer/test.sh, offline WebKit smoke checks and
  strict signature verification passed. Local ad-hoc signed Research Pro
  candidate in .build/Apple-first/Revision-14. No public release or DMG.

## Reproduction

Use the isolated desktop/macos workspace with its archived inputs, local
models and prior result files. Keep the first runs. The run identifier
selects output names and baselines; use the actual matching source revision.

- Prepare with `PAPER_SET=alignment node Writer/polar-evidence.mjs`.
  Run the Apple baseline on revision 13 with the new sample loader only.
- On clean output paths run `PAPER_SET=alignment PAPER_RUN=revision14 bash Writer/compare.sh papers apple`.
  Repeat for alignment-development and polar-development.
- Score with `PAPER_SET=alignment node Writer/polar-evidence.mjs revision13-apple revision14-apple`.
  Repeat for transfer, sensitivity and trace. Use revision12-apple as the
  prior for polar, independent and confirm.
- Use `PAPER_SET=evidence-regression PAPER_RUN=revision14 bash Writer/compare.sh papers verifier llama qwen apple`
  and the papers.mjs and cross-domain.mjs scorers for the four paths.
