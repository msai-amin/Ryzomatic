# Ryzomatic 0.9.2.4 (17) | macOS arm64

**Testing only.** Both DMGs built. The local gate (`python3 release924.py`) exited 1.
Do not promote. No notarization or publication. All tests were local, not an independent audit.

## Frozen results

[2,000 question IDs](questions924.json), 1,000 per answerability class from
[SQuAD 2.0 development](https://rajpurkar.github.io/SQuAD-explorer/), excluding earlier
sample IDs but not necessarily their paragraphs. Same supplied passage and saved
generator proposal across decision policies. This isolates verification, not the full
live preflight, retrieval and generation path. The retrieval run used the pre-final
dehyphenation build on plain text. [Ranks](retrieval924.json) use zero for missing.
[Standard](results924-std.csv) · [Research Pro](results924-pro.csv) · [Charts](reliability924.html)

| Metric | Standard | Research Pro | Gate |
| --- | ---: | ---: | ---: |
| 0.9.2.3 paired exact | 606 | 703 | no regression |
| 0.9.2.4 exact | 605 | 685 | 750 / 850 |
| Answerable attempted (previous) | 693 (694) | 748 (788) | no regression |
| Unanswerable refusals (previous) | 903 (903) | 952 (948) | 980 |
| Returned spans present in supplied evidence | 790/790 | 796/796 | 100% |
| Recall at 5 / 10, shared | 97.5% / 98.2% | same | 95% / 99% |
| Expected calibration error | 2.13% | 3.56% | at most 3% |
| SciFact | 70/188 | 70/188 | 80% |
| QASPER | 14/100 | 13/100 | 50% |
| SciQ | 73/100 | 78/100 | 85% |

Pro rejected four more unanswerable prompts but lost 18 correct answers.
Do not tune on these IDs. Review rejected correct spans on a separate development
split before changing the policy. A literal match does not prove correctness.

## Milestone evidence and remaining work

1. **Extraction.** Compare up to five passages, sentence retries, normalized alternatives
   and distinct-passage votes. Single-context metrics above do not validate consensus.
2. **Strict Academic Mode 2.3.** Screen dates, units, scope, polarity, entities,
   attribution, causation and reversed relationships. Heuristics can reject valid
   paraphrases. Abstains rather than generating a premise correction.
3. **Scientific reasoning.** Added design and significance warnings. Matched trials
   of raw DeBERTa (64/188) and MiniLM (54/188) did not beat the fitted classifier.
   No model replacement or broad quantization sweep. [Standard](science924-std.csv) · [Pro](science924-pro.csv).
4. **PDFs.** [100 documents](corpus924.sh), 2,751 pages. Both editions located
   200/200 sampled passage offsets with nonempty geometry. Page labels, sections,
   OCR confidence where available and document digests aid inspection; not cell-level
   table validation. Both located and answered the two graded probes:
   [Transformer BLEU 28.4](https://arxiv.org/pdf/1706.03762) and
   [BERT GLUE 80.5](https://arxiv.org/pdf/1810.04805). **198 human-checked prompts
   missing.** Neither 95% answer nor 99% citation-location accuracy on graded
   questions is established.
5. **Retrieval.** Section-aware lexical and semantic ranking, query expansion and
   contiguous context. Missed 18 source paragraphs at ten.
6. **Calibration.** Ten equal-width bins on non-refused answers. Compared beta,
   temperature and isotonic fits before evaluation; Standard uses beta and Pro
   identity. Wide conformal estimates are diagnostic only, not a guarantee.
7. **Shutdown and recovery.** Instrumented builds with onboarding skipped and
   previous resource trees dispatched actual AppKit menu equivalents (50 Q, 50 W,
   disposable homes). Standard 100/100, Pro 98/100. Pro's first two attempts hit
   the 20-second timeout during concurrent packaging. One lacked saved files.
   Median observed first window 1.045 / 1.038 seconds (100 / 98 observations);
   both missed one second. Separate uninstrumented app probes opened in
   0.985 / 0.903 seconds, but both external termination requests needed SIGTERM.
   Both saved valid JSON and exited zero. Journal recovery, newer-state protection,
   audiobook checkpoint clearing, layout and inference regression tests passed.
8. **Apple Silicon.** Memory-aware workers and idle unloading. 61-page endurance:
   2,139 searches in 90 s, thermal state peaked at 1. CPU vs Core ML on 20 claims:
   DeBERTa 12 correct each (0.81 / 2.91 s), MiniLM 10 each (0.63 / 3.22 s).
   No sustained full-library thermal or battery claim.
9. **Controls.** Each edition passed 500 templated preflight negatives, 200
   numeric extractions and 100 two-source selections. Neutral on 295/312
   mismatched claim/document pairs; not independent labels. Only 188 of 500
   required independent SciFact cases. [Standard](controls924-std.csv) · [Pro](controls924-pro.csv).
10. **Packaging.** External connections blocked in smoke tests, loopback permitted.
    Verified 5,865 / 5,874 resources, local inference, OCR, narration, export,
    citations, session replay and 5/5 adversarial regressions. Sampled RSS
    1.89 / 8.03 GiB, not total system or GPU memory. Zero leftover monitored
    processes. Standard reran against the original corpus after a fixture symlink
    failed. Local logs under `.build/924` are required for the gate.

Both read-only disk images passed hdiutil verification and strict ad-hoc arm64
signature checks. Main binaries, Info.plists and signed resource manifests matched
tested staging copies. Rebuild with `bash offline-dmg.sh Standard` and
`bash offline-dmg.sh Research-Pro` after provisioning model assets per README.

| Offline DMG | SHA-256 |
| --- | --- |
| Standard | `b303c4df161a48866f0f2ecdf722a5a8c06401a570d411f3974089af70a39268` |
| Research Pro | `6dceafd581e4503906e1796d23929949abaa0bf1d2fe602bcbd0f26d337340ef` |
