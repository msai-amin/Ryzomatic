# Ryzomatic 0.9.2.1 (14) release candidate

**Hold production promotion.** Both editions miss the refusal target. Pro loses
answerable accuracy. Do not treat an exact quotation or NLI score as proof.

## Paired evaluation

| Gate | 0.9.2 path | 0.9.2.1 path | Result |
| --- | ---: | ---: | --- |
| Retrieval Recall@10 >=90% | 207/250 | 244/250 (97.6%) | Pass |
| Llama 1B exact >=50% | 11/250 | 154/250 (61.6%) | Pass |
| Qwen3 8B exact >=80% | 180/250 | 161/250 (64.4%) | Miss |
| Llama refusal >=95% | 237/250 | 221/250 (88.4%) | Miss |
| Qwen refusal >=95% | 180/250 | 221/250 (88.4%) | Miss |
| Returned spans present in context | All | 203/203 and 210/210 | Pass |
| Improvement without regression | | Llama refusal and Qwen exact regressed | Miss |

[Passage ranks](retrieval-0.9.2.1.csv), zero for misses. [QA flags](verified-0.9.2.1.csv).
All 207 old retrieval hits retained; 37 added. Both models returned 29 answers
to unanswerable questions. Qwen gained 31 exact answers but lost 50. Balanced
accuracy rose from 248 to 375/500 and from 360 to 382/500 respectively.

The [SQuAD 2.0 dev set](https://rajpurkar.github.io/SQuAD-explorer/) split
excludes paragraphs sampled for 0.9.2 QA. Of the rest, indices divisible by
five supply calibration (50+50); others supply holdout (250+250), evenly
sampled by question ID per class. The retrieval corpus reuses all 1,204
paragraphs. Not training-disjoint or a third-party audit. Retrieval and QA
are **separate**: QA receives the gold paragraph, not search results. Raw
generator proposals were reused for paired scoring with the packaged policy.
Normalize case, punctuation, whitespace and articles. This is not an end-to-end
accuracy measurement. The app checks up to four passages; multiple candidates
can increase false positives.

The QA reader selects the best contiguous span (up to 40 tokens), comparing
its start/end logits against the no-answer token. Minimum margin 3, or 2 with
generator agreement; NLI contradiction >=0.65 vetoes. On calibration, margin
8 achieved 48/50 refusals but just 22/50 exact; 3 gave 42/50 and 32/50.
No retuning on holdout. The reader can override NONE. Margin is not a calibrated
probability. NLI on a constructed question/answer statement is an imperfect
false-premise check. The dashboard shows the selected candidate's signal,
not a comprehensive search for conflicting sources.

Qwen3 4B returned no usable spans on 50 answerable calibration items with
either stock or matched chat templates under the 96-token budget. This is a
pipeline compatibility result, not general model quality. Retain Llama 3.2 1B
in Standard and add Qwen3 8B in Pro. 4B is not included.

## Scientific evidence

[Per-item decisions](science-0.9.2.1.csv). Supplied evidence only; no generator.
English, convenience samples, not official leaderboard scores.

- [SciFact](https://github.com/allenai/scifact): first annotated evidence set
  for 188 labeled dev claims. NLI argmax correct 64/188, neutral 108, reversed
  16. The manuscript UI additionally requires 0.65 for either decisive label.
- [QASPER](https://huggingface.co/datasets/allenai/qasper): first 100 dev
  questions with a single extractive span and evidence in the first answer.
  14 exact, 76 abstentions.
- [SciQ](https://allenai.org/data/sciq): first 100 test items with answer in
  support text; 69 exact, 17 abstentions. Easier than unrestricted QA.

## Reproduction

Use an isolated directory (.build/921), with data/dev-v2.0.json and the
archives [scifact.tgz](https://scifact.s3-us-west-2.amazonaws.com/release/latest/data.tar.gz),
[qasper.tgz](https://qasper-dataset.s3.us-west-2.amazonaws.com/qasper-train-dev-v0.3.tgz)
and [sciq.zip](https://ai2-public-datasets.s3.amazonaws.com/sciq/SciQ.zip)
under data/. Build the Pro package first to populate qa/ and nli/. Compile
the README smoke source list replacing Acceptance.swift and Smoke.swift with
Evaluation.swift; put the executable beside a disposable Pro Offline copy.
Run with the data directory argument then --calibration, --holdout and
--holdout --retrieval separately. For paired ranks run the retrieval test with
7cedf45 Research.swift first and move retrieval.json to baseline-retrieval.json
in data/holdout. Run qwen4.sh only for the optional trial; merge its model/
into the disposable Offline/models/, use --calibration --stock4, then apply
template4.py to the disposable models directory and use --calibration --only4.
Never reuse results directories across different configurations.

    Offline/Piper/runtime/bin/python -IB measure.py .build/921 calibration
    Offline/Piper/runtime/bin/python -IB measure.py .build/921 science
    Offline/Piper/runtime/bin/python -IB measure.py .build/921 holdout

## Regression checks

Apple M5 Pro. 1,000 synthetic documents: cold index 6.70 s, cached 0.35 s,
search 8.4 ms. Restored 1,000/1,000; lock, tamper detection, interrupted write,
duplicate checks, cache repair and imported model preservation passed.
Detected 500/500 changed quotes and 500/500 numeric mutations, zero control
alerts. Four repository PDFs (61 pages), 2,304 searches in 90 s, nominal
thermal state, peak harness RSS 159.5 MiB excluding child processes. Not an
overnight endurance test or a measure of full inference memory.

UpgradeCheck seeded with 7cedf45, then read, saved and reopened by build 14:
document, note, project, version history, screening and research evidence intact.

Both mounted --offline suites passed with external outbound networking blocked
(loopback and local sockets allowed). Verified 5,858 files in Standard and
5,865 in Pro. Includes BM25 replacement/scope, three NLI outcomes, exact span,
abstention, telemetry persistence, OCR, citations, voices, M4B, project writing,
reviews, model management and Pro model switching. Each recovered and replayed
4/4 steps with 11 candidate passages. Not exhaustive GUI or accessibility QA.

Both read-only DMGs passed CRC and strict arm64 ad-hoc signature checks.
Not notarized. LaunchCheck used disposable homes. Standard first window 14.06 s
mounted, 7.93 s copied. Pro missed the 20 s check mounted and on the first
copied attempt under load, then opened in 0.87 s copied on retry. File caches
may affect results. Startup under load remains unresolved. Three orphaned
Ollama helpers after automated termination were stopped manually; normal quit
was not independently tested. No user installation was replaced.

SHA-256:

    939ca172f6c8386844b6cea8139b3cb90a09db5b2e0105f5040a1203f901afb7  Ryzomatic-0.9.2.1-Standard-arm64-offline.dmg
    b3de17f0abefe6def826a2209201b0774f88e18a02dd1afb3fba09ea0ee227a2  Ryzomatic-0.9.2.1-Research-Pro-arm64-offline.dmg
