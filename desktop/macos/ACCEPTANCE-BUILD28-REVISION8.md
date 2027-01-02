# Apple-first build 28: revision 8

**Test candidate only. Release blocked.** All five [revision 7](ACCEPTANCE-BUILD28-REVISION7.md)
span misses were recovered without losing previously exact citations. Fresh
full-text testing failed both the exact-match and unsupported-answer checks.
P1 was not changed.

## Scope

After strict verification and role reading, a single accepted direct answer
to a "Which" question may be extended with adjacent requested words, or
have a redundant parenthesized initialism removed if its expansion matches.
The revised span must be literal and uniquely anchored, preserve the previous
anchor start when available and pass the evidence checks. The original span
is audited; its confidence is not transferred. This step cannot promote an
abstention. No retrieval, routing, model weights or refusal thresholds changed.

## Existing checks

- All four Pro paths went from 13/18 to 18/18 exact on the 18 development
  abstracts with 18/18 supported answers and 0/18 false accepts. Recovered
  spans: 2D BAO measurements; dual hybrid accelerometer configuration;
  Barred spherules; purposive sampling; Dynamic Ordinary Least Squares.
- Earlier 170 QASPER items: 15 eligible questions rerun per path, 155
  unaffected results reused. No lost exact answers, answer coverage, retrieved
  references or exact citations. All four had 0/74 false accepts. Apple
  retained 56/96 exact and 73/96 answered. Its prior provider block on
  2002.08902 remains an open gate, not a successful abstention.
- Verifier and Apple strict controls each passed 12 boundary, 13 semantic and
  14 numeric checks plus 8/8 cited positives and 8/8 abstentions. Native
  build, Writer/test.sh, offline WebKit and signed Research Pro candidate
  verification passed. No DMG or production release.

## Full-text validation

40 previously unused QASPER v0.3 training-split papers (1,891 paragraphs).
Distinct document IDs and normalized titles checked against earlier sets.
The benchmark uses full article text for retrieval, not PDF layout or OCR.
Inputs and labels were pinned before inference. This split permits a single
annotator, unlike the earlier consensus sets. It is a new evaluation for
this project, not evidence that pretrained models never saw these papers.
No tuning or relabeling after scoring. Reference spans in abstracts were
excluded. All scores below use strict answers, not raw generator drafts.

The randomly ordered 24 papers had no "Which" questions, so a separate
16-paper sample targeted that form. Each set is half unanswerable. The
retriever found 8/12 and 5/8 exact reference spans respectively. Across
both sets every path scored 0/20 exact. Case differences and partial names
remain misses. No provider blocks, execution errors or unanchored outputs.

| Path | Random answered /12 | Random false accepts /12 | Focused answered /8 | Focused false accepts /8 |
| --- | ---: | ---: | ---: | ---: |
| Apple | 4 | 3 | 3 | 6 |
| Verifier only | 4 | 3 | 3 | 4 |
| Llama | 4 | 3 | 3 | 4 |
| Qwen | 5 | 4 | 3 | 4 |

Paired controls: the 24-paper run used the prior implementation; for the
16-paper set the test harness reproduced the prior supplement path without
the new boundary step. All four paths retained the same answer/refusal
decisions and exact scores. The sole changed focused span per path was
"private English" to "private English news" on 2002.11402, still a false
accept. The new rule did not improve these out-of-sample results.

Apple returned tasks for datasets and languages for genres. A citation alone
does not establish that the passage answers the requested semantic role.
Review single-annotator negatives independently before treating them as
training labels. Prioritize role checks and retrieval on separate development
papers, then reserve a new full-text set.

## Reproduction

From desktop/macos with the existing evaluation archives, previous fixtures
and local models, prepare each new split with `PAPER_SET=full node Writer/papers.mjs`
(also `focused`). Use `PAPER_SET=full PAPER_RUN=revision8 bash Writer/compare.sh papers verifier apple llama qwen`
on clean result paths; repeat for focused and cross. Generate revision7 controls
before comparison. For original, holdout, blind, fresh and unseen, additionally
set `BOUNDARY_DELTA=1` to reproduce incremental checks. Score with
`PAPER_SET=full node Writer/papers.mjs revision8-verifier revision8-apple revision8-llama revision8-qwen`
or the corresponding set. For cross use Writer/cross-domain.mjs with the same
arguments. Full, focused and holdout are expected to exit nonzero.
