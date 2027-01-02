# Apple-first build 28: M7, revisions 20-23

**Release blocked.** Earlier gains are intact, but new academic answer
coverage is zero. The new two-sentence verifier succeeded on controlled
examples and was never reached on the new abstract benchmark. No P1 edits,
model replacement, provider switch, threshold changes or DMG release.

## Verification changes

- Revision 20: within a contiguous, uniquely anchored pair, bind a subject
  to a pronoun, typed reference or explicit acronym, a proposition to an
  explicit response, or a symmetric relation to both endpoints. No joining
  across pages, documents, unrelated sentences or line breaks. This is a
  bounded extension, not general-purpose coreference resolution.
- A new link needs attribution, preflight, relation, citation, and matching
  verdicts from the same offline NLI model on the resolved statement and on
  the original pair. These are two inputs, not independent models.
  Yes requires entailment >= 0.90 and contradiction <= 0.10. No requires
  local negation, contradiction >= 0.70 and entailment <= 0.30. Store both
  scores and highlight the original pair. An unresolved counterclaim can
  veto a verdict but cannot supply one.
- Revision 21: Apple NaturalLanguage proposes an English subject/predicate
  boundary only for previously unparsed questions. Reject ambiguous splits.
- Revisions 22 and 23: exclude study objectives, questions, hypotheses and
  inconclusive statements from outcome evidence before inference.

## New independent academic benchmark

[PubMedQA](https://pubmedqa.github.io/), expert-labeled
[ori_pqal.json](https://github.com/pubmedqa/pubmedqa/blob/master/data/ori_pqal.json).
Custom English subset, not the official score. Four groups of 40 distinct
PMIDs, each 16 yes, 16 no and 8 maybe. Inputs and decisions separately
hash-pinned before inference. Only IDs, questions and abstract contexts
entered the paper runner. Excluded long answers, conclusions, metadata
and gold decisions. The source has question labels, not independently
adjudicated proof spans. A multi-sentence section does not guarantee that
a question requires multiple sentences. Not full papers, PDFs or OCR.

| Set, final Apple run | Parse failures | All preflight | Attribution | Provider declined | Quoted | Verified yes/no |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| First | 25 | 0 | 15 | 0 | 19 | 0/32 |
| Confirmation | 17 | 1 | 21 | 1 | 18 | 0/32 |
| Reserved | 22 | 1 | 16 | 1 | 18 | 0/32 |
| Final blind | 15 | 4 | 21 | 0 | 16 | 0/32 |

The first three groups informed subsequent work. Only the last 40 are a
blind estimate for revision 23. On these, no definite verdict on 8/8
uncertain items, but also none on 32/32 answerable items. Precision is
undefined. Quotes are not verified answers. Across 160 unique abstracts,
no pair reached both inference checks. The two provider declines are not
counted as successful refusals. The academic scorers exit nonzero.

- Grammar reduced parse failures from 30 to 25 on the first group and
  19 to 17 on the second, without adding verified answers.
- On 10340286 and 16968876 (maybe), research aims generated unsupported
  affirmative verdicts. Both were removed by the objective gate. One
  aim-only quotation disappeared; the scorer flags this for review.
- On 25475395 an affirmative matched the gold label but the cited sentence
  explicitly called the evidence inconclusive. Revision 23 withheld the
  verdict while preserving the quote. The lost raw label match remains
  flagged; it was not a grounded answer.

## Regression checks

- All 216 prior Apple questions: 2,667 original candidate positions,
  quotes, primary citations, both alternatives and all six verdicts
  preserved against revision 19. Parse failures 35 to 32. Six verified
  affirmatives out of 99, five primary reference matches and one alternate.
  No verified negatives out of 95. Four unsupported quotes remain on 22
  unsupported questions. No new unsupported verdicts.
- Revision 20 reran 216/216, then 36, 118 and 5 affected rows in revisions
  21, 22 and 23. The 294-question regression suite reran 35, 8, 16 and 1
  rows per path respectively, reusing unaffected rows. No lost exact
  answers, coverage, source changes or new false accepts on Apple, verifier,
  Llama and Qwen. Cross-domain abstracts retained 18/18 exact answers and
  18/18 refusals per path. Existing failures: Apple provider decline,
  one focused and three premise false accepts per path, plus one full
  and one reserved false accept on Qwen.
- Apple and verifier-only passed 275 attribution controls each, 8/8
  sourced answers and 8/8 refusals, conflict vetoes and pair citation
  offsets after reopen. Separate positive-coverage diagnostic: 3/12
  linked examples verified (one no, two yes), nine missed. Two prior
  weak passive denials still withheld. Not counted as answered controls.
- arm64 build, Writer/test.sh, pinned models, packaged offline WebKit
  checks and strict ad-hoc signature verification passed. Test app:
  .build/Apple-first/Revision-23/Ryzomatic Research Pro.app.

## Reproduction

From desktop/macos with archived prior inputs and outputs. Run labels do
not switch the runtime implementation. First-run output is protected.
The comparison stages require the corresponding earlier results.

- Put the linked source in Writer/evaluation/ori_pqal.json. Prepare
  pubmed, pubmed-confirm, pubmed-reserved and pubmed-final in that order
  with `PAPER_SET=pubmed node Writer/pubmed-evidence.mjs`, changing the set.
- Run `PAPER_SET=pubmed-final PAPER_RUN=revision23 bash Writer/compare.sh papers apple`
  and score with `PAPER_SET=pubmed-final node Writer/pubmed-evidence.mjs revision23-apple`.
  Repeat for other sets. Compare with archived 19-22 for the first,
  20-22 for confirmation and 21-22 for reserved.
- For older groups use polar-development, negative-development and
  denial-development with the Apple runner, then polar-evidence.mjs by
  cohort. For evidence-regression use verifier llama qwen apple, then
  papers.mjs and cross-domain.mjs. See revision 19 for the cohort names.

Next isolate candidate generation: measure recall of the complete linked
premises against independently annotated multi-sentence rationales before
any model integration. Neither relaxing NLI cutoffs nor tuning to the last
40 questions addresses the observed failure.
