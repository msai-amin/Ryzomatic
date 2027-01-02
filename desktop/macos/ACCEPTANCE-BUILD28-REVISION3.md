# Apple-first build 28, research revision 3

Follow-up: [revision 4 holdout and Apple refusal checks](ACCEPTANCE-BUILD28-REVISION4.md).

Local Research Pro arm64 candidate. **Not release-ready.** The former
blind sample is now a regression set. These custom QASPER samples are
not independent validation, official benchmark scores, or tests of PDF
extraction. See the [prior run](ACCEPTANCE-BUILD28-REVISION.md) for
sample selection and original failures.

## Strict Academic Mode 3.0 Preview

The frozen 64-paper sample has 32 answerable questions and 32 unanimous
negatives. Original top-three recall remains 20/32 and expanded recall
32/32. The same ranked passages are used as in revision 2. The runner
sees questions and paper text, not reference answers. Full model runs
use the packaged Pro verifier. Exact means the answer matches a reference
after whitespace normalization and is a literal span of its cited paragraph.

| Strict path | Exact before | Exact now | Answered now | False accepts |
| --- | ---: | ---: | ---: | ---: |
| Verifier only | 9 | 18 | 23 | 0 |
| Apple Intelligence | 11 | 20 | 27 | 0 |
| Llama 3.2 1B | 9 | 18 | 24 | 0 |
| Qwen 3 8B | 11 | 20 | 27 | 0 |

Across 118 papers per path, the same nine targeted answers were recovered
in all four strict runs. No prior exact match, its source paragraph or
previously answered positive was lost. All 54 unanimous negatives were
refused by each strict path. These are repeated measurements on the same
questions, not 216 independent negatives. On the original 64, proposals
alone still had 12 Apple, 1 Llama and 4 Qwen false accepts.

The nine targets were previously outside the top three. Four were
abstentions and five were partial or differently scoped answers on the
verifier path. Examples include returning the size with its unit and
distinguishing a comparison system from one version of that system.
Focused reads use the original premise check, a separate reader without
a generator proposal and a source boundary check. They reject conflicting
results and do not reuse a focused question's confidence. Contextual
inferences are labeled for review with links to the supporting passages.
In particular the count after segmentation is evidence about corpus size,
not an independent assertion that every token was used in training.
An existing exact match, BIBREF9, is still a reference placeholder and
not a resolved publication link.

## Additional controls

- **Former blind sample, 22 papers:** all four strict paths went from
  1/6 to 0/6 false accepts. Apple and Qwen retained 6/16 exact and
  10/16 answered; verifier and Llama retained 5/16 and 9/16. On
  1907.01339 neither a task description nor an unresolved formula identifies
  the labeling scheme. Six negatives cannot establish general reliability.
- **Development holdout, 32 papers:** 0/16 exact and 0/16 false accepts
  for all four strict paths. Verifier, Apple and Llama answered seven,
  Qwen six. Apple again blocked one answerable input in the proposal and
  strict runs. The scorer exits nonzero. No provider substitution or credit
  for a refusal. Retrieval contained 10/16 references after expansion.
- **Paired synthetic controls:** Apple with Pro verification and verifier
  alone each had 8/8 exact with sources, 8/8 abstentions, no wrong sources.
  Proposal-only paths are not interchangeable with strict results.
  Additional controls cover unresolved formulas, named tagging schemes,
  conflicting studies, named baselines, binary features and test data.

## Writer and desktop

Right-click and Control-click on reader PDFs target the clicked page or
the selection under the pointer. Copying a quote with one page citation
requires a single-page selection. Source and comparison panes use their
own documents. Writer opens the review sheet, not automatic generation.
Offscreen PDFKit event/dispatch tests, offline browser text and blank-page
clicks, WebKit selection delivery, a 300-page 43,504-word document, tracked
edits, protected citations, linked Zotero fixtures, equations and PDF
export passed. This was not a live Word or Zotero session.

| Provider | Synthetic edits /10 | Preserved markers /5 | Unchanged originals /16 | Restored sentences /16 |
| --- | ---: | ---: | ---: | ---: |
| Apple | 10 | 5 | 11 | 11 |
| Llama | 7 | 5 | 12 | 5 |
| Qwen | 8 | 5 | 16 | 15 |

The packaged subject-verb case and four CSL styles passed. BYO GGUF
import, invalid header and duplicate rejection, private and custom-port
generation, removal and model isolation passed in a disposable store.
The ad-hoc signed candidate is in `.build/Apple-first/Revision-3/`.
Signature, pinned models and network-denied WebKit tests passed. No P1
changes, model updates, installation, notarization or DMG rebuild.

## Reproduction

Use the [build 28 prerequisites](ACCEPTANCE-BUILD28.md) and saved
revision 2 retest results. Run from `desktop/macos` in the Writer worktree.
Use each of `original`, `blind` and `holdout` for PAPER_SET:

    PAPER_SET=original PAPER_RUN=revision3b bash Writer/compare.sh papers verifier apple llama qwen
    PAPER_SET=original node Writer/papers.mjs revision3b-verifier revision3b-apple revision3b-llama revision3b-qwen

    bash build.sh
    bash Writer/test.sh
    bash Writer/compare.sh apple
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict
    bash Writer/compare.sh papers edits-apple edits-llama edits-qwen byo
    node Writer/test-image.mjs Research-Pro --build28
    node Writer/test-image.mjs Research-Pro --build28 --compare
    bash Writer/package-offline.sh Research-Pro --candidate
