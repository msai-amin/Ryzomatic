# Ryzomatic 0.9.2 (13) · release candidate

**Not cleared for production use.** Strict extraction preserves provenance but
can return an irrelevant span. Human checking is necessary. No model met the
refusal target. Retrieval missed the target. These results are from internal
testing on independently authored public questions, not a third-party audit.

## Acceptance gates

| Gate | Result | Status |
| --- | --- | --- |
| 500+ independent questions | 500 unique question IDs, identical for both models | Met |
| 1,000+ test documents | 1,000 synthetic text files; 1,204 indexed benchmark paragraph records | Met for count, not full papers |
| Source traceability 100% | Llama 41/41 and Qwen 305/305 non-refused spans matched their supplied source | Met on fixture |
| Fabricated quotation detection >=99% | 500/500 controlled changes | Met on templates |
| Numerical discrepancy detection >=98% | 500/500 controlled changes | Met on templates |
| Retrieval Recall@10 >=90% | 210/250 = 84%; 187/250 first | Missed |
| Refusal on unanswerable questions >=95% | Llama 228/250 = 91.2%; Qwen 173/250 = 69.2% | Missed |
| Research evidence recovery 100% | Four steps and all recorded candidate passages recovered and replayed per completed run | See regression notes |
| Offline regressions | Both mounted editions exited successfully with external outbound networking blocked | Passed for suites run |

## Independent QA scorecards

[Question-level results and failures](results-0.9.2.csv). A rank of zero means
the expected passage was outside the top ten. Blank means not evaluated.
A refusal has no returned span and is excluded from the traceability denominator.

| Strict-mode outcome | Llama 3.2 1B | Qwen3 8B |
| --- | ---: | ---: |
| Exact on answerable | 13/250 (5.2%) | 190/250 (76.0%) |
| Wrong non-refusal on answerable | 6 | 38 |
| Refused answerable | 231 | 22 |
| Answered despite missing evidence | 22 | 77 |
| Correct across balanced questions | 241/500 (48.2%) | 363/500 (72.6%) |

We used the [Stanford SQuAD 2.0 development set](https://rajpurkar.github.io/SQuAD-explorer/)
(Rajpurkar et al., CC BY-SA 4.0). From each answerability stratum sorted by ID,
take 250 evenly spaced items. Generation receives the labeled context directly;
this is not an end-to-end retrieval score. Both models ran through the same
0.9.2 extractive path using the existing offline runtime and model files,
temperature zero, seed 42, 8K context, 96-token response limit. Compare against
any reference span after lowercasing, stripping punctuation, splitting whitespace
and removing English articles. This is a local metric, not an official leaderboard
submission. An out-of-context answer rejected by the app counts as abstention.
The benchmark does not measure free-form reasoning, scientific correctness,
or performance on unseen proprietary PDFs. Prior model exposure is unknown.

Retrieval independently indexes each development paragraph as one local document,
then uses hybrid query variants, adjacent chunks and the
[quantized MiniLM cross-encoder](https://huggingface.co/Xenova/ms-marco-MiniLM-L-6-v2).
The positive set has one original paragraph per answerable question. Rank counts
passages; any other paragraph is a miss even if it also contains a valid answer.
With one relevant passage, mean precision at ten using a fixed denominator
is 210/2500 = 8.4%, with a theoretical maximum of 10%.

Quotation substitutions and changes to units, doses, p-values, participant counts
and percentages use repeated templates. All 500 unchanged controls avoided alerts.
These tests do not establish the same rates for paraphrases, OCR errors or real
scientific manuscripts. Reasoning flags and bias worksheets are review aids.

## Reproduction

Use a new test directory and the mounted Pro app symlink from README.md. Place
the [development JSON](https://rajpurkar.github.io/SQuAD-explorer/dataset/dev-v2.0.json)
beside the runner as dev-v2.0.json. The runner checks its SHA-256. Reuse a
directory only for resuming the exact same experiment. From desktop/macos:

    swiftc Citations.swift Workspace.swift Models.swift Knowledge.swift Integrity.swift Academic.swift Ranking.swift Maintenance.swift GraphTools.swift Extraction.swift Discussion.swift Lab.swift Project.swift Intelligence.swift Review.swift Local.swift Audiobook.swift Narration.swift Research.swift Evaluation.swift -o "$testdir/evaluate"
    "$testdir/evaluate" "$testdir"
    "$testdir/evaluate" "$testdir" --retrieval
    python3 scorecard.py "$testdir" results-0.9.2.csv

Use the README smoke command with --acceptance for mutations, backups and
1,000-document indexing, --endurance for repository PDFs and --offline for
the mounted suite. No evaluation dataset or private library is shipped.

## Regression notes

- Both DMGs passed checksum verification and strict ARM64 ad-hoc signature checks.
  Standard verified 5,849 resource files; Pro verified 5,856. Not notarized.
- Round-trip session equality, including all four steps, metadata and candidate
  passages (Standard 11/11, Pro 12/12), passed. Replay generated four responses
  in each case. This is evidence recovery, not a guarantee of identical output.
- The offline harness ran with sandbox-exec restricting outbound connections to
  loopback and Unix sockets. It exercised the packaged runtimes, not every GUI path.
- Native reader checks rendered nonblank at 1020x640, 1320x830 dark and 1440x900.
  VoiceOver and full interactive keyboard testing remain unverified: Accessibility
  automation was not authorized. No system permissions were changed.
- One repository guide and three PDF test fixtures (61 pages) sustained 2,223
  searches over 90 seconds, nominal thermal state, peak process RSS 164 MiB.
  No overnight run, sustained battery test or large real-world PDF collection
  was verified. The separate synthetic library restored 1,000/1,000 files.
- UpgradeCheck.swift seeded an isolated library using the 0.9.1 source at
  fb66993. The 0.9.2 reader loaded, saved and reopened the document, project,
  reviewer stage, notes, history and research evidence. No personal data used.
