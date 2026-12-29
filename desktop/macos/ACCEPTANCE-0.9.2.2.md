# Ryzomatic 0.9.2.2 (15) candidate

**Production promotion blocked.** Higher refusal came at a measurable cost in
correct answers. The reliability display is experimental. Check citations and
do not treat the verifier's output as a factual determination.

## Paired results

[Question-level flags](paired-0.9.2.2.csv). Each model receives the same 250
answerable and 250 unanswerable questions. EM excludes refusals from the
numerator, not the denominator. Traceability checks literal presence, not
whether the answer is correct.

| Metric | Standard | Pro | Target |
| --- | ---: | ---: | ---: |
| Recall@10, shared retrieval | 246/250 | 246/250 | 98% |
| Generator only, exact | 12/250 | 178/250 | diagnostic |
| Prior policy, exact | 172/250 | 176/250 | diagnostic |
| Strict 2.1 exact | 138/250 (55.2%) | 157/250 (62.8%) | 70% / 82% |
| Prior policy, refused when missing | 232/250 | 230/250 | diagnostic |
| Strict 2.1 refused when missing | 239/250 (95.6%) | 244/250 (97.6%) | 97% |
| Returned span trace | 160/160 | 171/171 | 100% |
| Returned span ECE | 8.07% | 5.78% | <=5% |
| SciFact | 64/188 | 64/188 | 75% |
| QASPER | 11/100 | 10/100 | 40% |
| SciQ | 67/100 | 76/100 | 80% |

Compared with the previous policy on identical proposals, Pro refused 14 more
unanswerable questions but lost 19 exact answers. Standard gained 7 refusals
and lost 34 exact answers. No claim of an overall accuracy improvement.

## Method and limitations

- [SQuAD 2.0 dev](https://rajpurkar.github.io/SQuAD-explorer/). Training the
  logistic score used 600 prior development questions per edition. The first
  pilot used 500 new questions on disjoint paragraphs and identified a
  paragraph-wide negation bug. Negation now checks the best matching sentence
  containing the span. Only five paragraphs remained unused, so the **final**
  500 IDs exclude all prior QA samples, including the pilot, but reuse passages.
  No training-disjoint guarantee. Public questions, internal evaluation.
- QA uses the supplied context, not retrieval results; retrieval searches all
  1,204 paragraph records independently. English-only features include reader
  margin, generator agreement, lexical overlap, NLI, span length and premise
  checks. The live app considers four passages with a rank penalty. Hard
  checks can be over-conservative; relationship detection handles simple
  reversals only. Confidence uses a regularized logistic fit, cutoff 0.55,
  tie refusal within 0.04. ECE uses 10 equal-width bins of non-refused spans.
- Scientific datasets and subsets as in [0.9.2.1](ACCEPTANCE-0.9.2.1.md).
  QA uses the edition reader with no proposal and up to 1,800 characters of
  labeled evidence. SciFact uses argmax, not the UI's confidence cutoff.
  See [Standard](science-std-0.9.2.2.csv) and [Pro](science-pro-0.9.2.2.csv).
- Both editions refused five synthetic adversarial prompts. This is a small
  regression check, not sufficient evidence of general false-premise detection.
  Ingesting [Attention Is All You Need](https://arxiv.org/pdf/1706.03762) and
  [BERT](https://arxiv.org/pdf/1810.04805) together tested retrieval, generator,
  verifier and page location. Both returned and located 28.4 BLEU. Both
  abstained on 80.5% GLUE (Standard confidence, Pro NLI conflict). One of two
  passed per edition. Expected values checked against the abstracts; no GUI
  click-through or independent human adjudication.

## Model comparison

Development screening, not headline metrics. Same 100 calibration items at
margin 3, case-insensitive raw exact match: RoBERTa 33 exact and 42 refusals
(3.3 s), [DeBERTa-v3-large](https://huggingface.co/sjrhuschlee/deberta-v3-large-squad2)
[int8 ONNX](https://huggingface.co/onnx-community/deberta-v3-large-squad2-ONNX)
39 and 43 (12.5 s). Pro uses the latter; Standard keeps the compact reader.
On 60 labeled SciFact train examples, small NLI scored 23, large 22, a
SciFact-specific checkpoint 45. The latter has noncommercial terms and may
have seen those examples; excluded from both images. MiniLM won 20/20 three-way
comparisons; the tested quantized BGE conversion won 0/20. This is a failed
conversion trial, not a general BGE quality result. Keep MiniLM and small NLI.

## Reproduction

From desktop/macos, use a disposable .build/922 directory. Keep .build/921
models and data per the previous scorecard. Set up proModels/qa pointing to
candidates/qa and proModels/nli to .build/921/nli. Place the previous Pro
Offline folder beside the runner and copy dev-v2.0.json into .build/922/data.
Build Evaluation.swift per 0.9.2.1. Use --fresh for the pilot followed by
--final and --final --retrieval with this data directory. Don't reuse cached
proposals across changes to model or prompt. With the bundled Python -IB:

    compare922.py                     # after bash candidates.sh, evaluation only
    accuracy922.py std fit            # rewrites policy-std.json; repeat for pro
    accuracy922.py std score          # repeat for pro
    measure.py .build/921 science std # repeat for pro
    paired922.py

Build each offline DMG as described in README. Copy signed apps to
.build/922/installed. For each edition place the compiled smoke executable in
.build/922/stdtest or protest with Offline linked to the corresponding
Contents/Resources/Offline. Put transformer.pdf and bert.pdf in .build/922.
Compile LaunchCheck.swift to .build/922/launch. Run the following checks
sequentially; the process scan must not see another active copy of the app.

    python3 -B test_arbitrate.py
    python3 release922.py std offline
    python3 release922.py std launch
    python3 release922.py pro offline
    python3 release922.py pro launch
    python3 release922.py

The last command must exit zero before approval. This is a local gate, not a
GitHub branch protection rule. Missing inputs or failed tests block promotion.

## Package verification

Apple M5 Pro, macOS arm64. Both read-only images passed checksum verification,
strict signature verification and signed-resource manifest comparison with the
staged test installations. Ad-hoc signed, not notarized. Offline suites
restricted outbound traffic to localhost and Unix sockets. Both exited zero
with no residual workers on isolated checks (5,859 Standard resources and
5,867 Pro). Includes local model use, TTS, OCR, citations, reviews, session
replay and model management. A separate 1,000-document suite passed restore,
tamper, interrupted-write and repair checks. No overnight test.

## Startup and shutdown

The launch harness starts the copied app binary with a fresh isolated home,
checks for a full-sized window and library lock, and requests termination.
Neither a warm file cache nor other workloads were controlled.

| 100 attempts | Standard | Pro |
| --- | ---: | ---: |
| Successful launches | 98 | 100 |
| Median observed first window | 0.935 s | 0.851 s |
| Slowest observed window | 1.522 s | 1.296 s |
| Window timeouts (20 s) | 2 | 0 |
| Normal exits confirmed | 0 | 0 |
| Remaining processes after sequence | 0 | 0 |

The 3 s target is met only for observed windows, not Standard timeouts. A
separate preliminary Standard launch under load took 13.26 s. In both 100-run
series the app exited with signal 15; the harness allows 0.5 s before SIGTERM.
Normal Finder quit and cleanup after an abrupt termination during active
inference remain unverified. WorkerCheck.swift independently stopped three
live child processes, repeated shutdown and rejected a late launch.
The local gate exited nonzero. Keep these images for testing only.

SHA-256:

    bc01a08c5efae236af99b483498df7a4707184652cfb4c5675cb267223fdbcd1  Ryzomatic-0.9.2.2-Standard-arm64-offline.dmg
    1894fb8b1f9e13a4f36e8e3cf1961778b322c6548d9000e02ad40fba33978c00  Ryzomatic-0.9.2.2-Research-Pro-arm64-offline.dmg
