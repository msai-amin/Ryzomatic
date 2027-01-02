# Apple-first build 28: revision 19

**Test candidate only. Release blocked.** Ten additional questions, seven
with negative labels, now reach evidence screening. No additional academic
yes/no verdicts passed. P1 was not changed.

## Parsing and attribution

- Parse the positive proposition in direct property, passive, capability
  and action questions. Bind the speaker, predicate and complement.
  Do not treat a failure to do something as inability to do it.
- Scope auxiliary contractions, unqualified zero objects and "without
  harming" result clauses. Reject uncertain statements, mismatched
  subjects and outcomes, and unsupported inferences from silence.
  The zero-object paraphrase is for alignment and relation checking;
  inference still sees the original zero object. Mark the literal source.
- Preserve specialized measurement, comparison and joint ownership checks,
  preflight, relation checks, literal anchors, reader vetoes and conflicts.
  Yes requires entailment >= 0.90 and contradiction <= 0.10. No requires
  local negation, contradiction >= 0.70 and entailment <= 0.30.
- Apple and verifier-only: 225 attribution controls passed, including
  42 added cases (16 no, 3 yes, 23 abstain). Two further direct denials
  about testing on English remain missed negatives: contradiction 0.6672
  for the corpus and 0.6704 for the model. Both reached inference and
  abstained. They are not counted as successes among the 225.
- Both paths passed 8/8 sourced answers and 8/8 refusals on paired
  controls, plus citation persistence, alternate source, conflict,
  provider-decline and scope checks.

## Earlier Apple papers

All 206 questions reran. Question-level parse failures fell from 44 to
34. Of the 126 newly screened passages, 117 stopped at attribution and
nine at preflight. Of the 184 answerable questions, the number whose
best retrieved reference stopped at parsing fell from 34 to 25; the
number stopping at attribution rose from 112 to 121. The remaining
newly parsed question had no reference in the pool. One hypothetical
crowdsourcing passage now fails attribution instead of inference.

| Label | Questions | Reference retrieved | Quoted | Correct verdict | Primary grounded |
| --- | ---: | ---: | ---: | ---: | ---: |
| Yes | 94 | 84 | 31 | 6 | 5 |
| No | 90 | 74 | 24 | 0 | 0 |
| Unsupported | 22 | n/a | 4 | 0 | 0 |

These outcome counts match revision 18. All 2,543 candidate positions,
answer texts, primary citations, existing verified alternatives and
verdicts were preserved. Both alternate citations remain verified; one
grounds the sixth affirmative answer. The four unsupported quotes remain
a failure even though none carried a yes/no verdict.

## Fresh validation

Ten document-disjoint QASPER papers with 24 existing annotations, two
or three independent workers per question, excluding the question writer.
Unanimous labels. No previous document IDs, normalized titles or questions.
Input and reference hashes pinned before baseline inference. Candidate
frozen before scoring. These are article texts, not scans or new reviews.

| Label | Papers | Retrieved, 18 to 19 | Quotes | Verified verdicts, 18 to 19 |
| --- | ---: | ---: | ---: | ---: |
| Yes | 5 | 5 to 5 | 1 | 0 to 0 |
| No | 5 | 3 to 3 | 2 | 0 to 0 |

The explicit-no sample name does not imply that every negative has
explicit textual support. Retrieval accepts any worker-cited body
paragraph. Only one worker per negative supplied a locatable body
paragraph, so there is no independent citation consensus on those items.
All three quotes missed the annotated paragraphs. Eight questions
stopped at attribution and two at retrieval. A statement denying entity
classification does not deny experimentation in other languages.
There are no fresh unsupported questions in this set.

The local QASPER splits have no remaining unused negative papers under
these selection rules. For the next blind round, obtain new documents
with independent annotations for the exact actor, denied predicate,
complement and supporting span, plus matched unsupported controls.
Prioritize attribution across linked sentences without merging claims
from unrelated passages.

## Other checks

- Targeted 294-question regression: reran 35 affected rows per path and
  reused 259 unaffected rows per path. No lost exact answers, coverage
  or sources and no new false accepts on Apple, verifier, Llama or Qwen.
  Cross-domain abstracts retained 18/18 exact and 18/18 refusals each.
- Existing failures: one Apple holdout provider decline, one focused
  and three premise false accepts per path; Qwen additionally has one
  full and one reserved false accept. The academic evidence and affected
  regression scorers still exit nonzero. No thresholds were lowered.
- Native arm64 build, Writer/test.sh, offline WebKit smoke checks, pinned
  verifier models and strict signature verification passed. Local ad-hoc
  signed Research Pro app in .build/Apple-first/Revision-19. No DMG
  or release.

## Reproduction

From desktop/macos with matching source revisions, archived evaluation
inputs and unused output paths. PAPER_RUN labels results, not runtime code.

- Prepare with `PAPER_SET=explicit-no node Writer/polar-evidence.mjs`.
  Baseline was revision 18 with sample loading only.
- Run `PAPER_SET=explicit-no PAPER_RUN=revision19 bash Writer/compare.sh papers apple`
  and repeat with polar-development, denial-development and negative-development.
- Score with `PAPER_SET=explicit-no node Writer/polar-evidence.mjs revision18-apple revision19-apple`
  and repeat with polar, independent, confirm, transfer, sensitivity, trace,
  alignment, clauses, complements, semantic, context, denial and divergent.
- Run `bash Writer/compare.sh verifier` and `bash Writer/compare.sh apple-strict`.
- Run `PAPER_SET=evidence-regression PAPER_RUN=revision19 bash Writer/compare.sh papers verifier llama qwen apple`
  then the papers.mjs and cross-domain.mjs scorers for all four paths.
