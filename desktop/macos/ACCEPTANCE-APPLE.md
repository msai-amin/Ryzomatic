# Desktop 0.10.0, Apple-first build 28

**Update:** [Real-paper benchmarks and both build 28 DMGs](ACCEPTANCE-BUILD28.md)
supersede the synthetic-only and package status below.

**Decision:** prefer Apple Intelligence for general use. Retain both local
models, BYO and the independent verification engines. This is a local test
build, not release approval or evidence of equivalence on academic corpora.

## Comparative checks

One Apple Silicon Mac, English synthetic text. The generation paths use their
production prompts, formats and validators, not identical raw token streams.
The proofreading cases informed development. The paired questions were added
after freezing the application code and were not used to tune the providers.
No private documents, API keys or live library were used.

| Path | Exact proofreading | Markers retained | Exact span and source | Unsupported: abstained |
| --- | ---: | ---: | ---: | ---: |
| Apple Intelligence | 10/10 | 5/5 | 7/8 | 7/8 |
| Llama 3.2 1B | 7/10 | 5/5 | 1/8 | 8/8 |
| Qwen 3 8B | 4/10 | 5/5 | 8/8 | 8/8 |
| Pro verifier without generation | n/a | n/a | 8/8 | 8/8 |
| Apple + Pro Strict Academic Mode 3.0 Preview | n/a | n/a | 8/8 | 8/8 |

The first three span rows measure proposals after literal matching, without
the independent verifier. Each pair has two passages, one answerable question
and one unsupported question. Abstention includes rejected nonverbatim output.
The last two rows include the packaged ranker, preflight and verifier. They
start with the candidate passages, not PDF ingestion or library retrieval.
The no-generator run denied network access. Apple's system model requires
access to macOS services, so the Apple runs used normal system access.

- Apple alone missed "amber glass" and proposed 64 for divergence where the
  source said convergence. The strict path answered the first and abstained
  on the second. Llama's high abstention rate came with very low coverage.
- For a separate two-source comparison, Llama and Qwen generated sentences
  containing both measurements. Apple's output failed the measurement check,
  so the app showed both source quotations. That is not a generated success.
- On a separate location question, Apple and Qwen produced the correct cited
  answer and abstained for an unreported director. Llama showed closest
  passages on the location question and did not give a clean abstention for
  the director question. All three passed the simple chat and term-output checks.
- The local comparison used the Pro image's model files in a disposable,
  loopback-only Ollama instance on a nondefault port via the BYO client.
  No arbitrary third-party model, production server or fresh GGUF was tested.

Before considering removal, compare document-disjoint answers and citations,
false accepts, coverage, calibration, long-context synthesis, resource usage
and offline startup on more Macs, including ones without Apple Intelligence.
These small counts do not replace the scientific regression suite. The
staging check confirmed pinned research model hashes only. No scientific
model or P1 extraction change is part of this provider decision.

## Reproduction

From desktop/macos with the matching pinned RC2 images under .build:

    bash build.sh
    bash Writer/test.sh
    bash Writer/compare.sh checks
    bash Writer/compare.sh apple
    bash Writer/compare.sh local
    bash Writer/package-offline.sh Research-Pro --app
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict

Build 28 was compiled for arm64 with a macOS 14 deployment target and a
weak link to Foundation Models. The signed Research Pro app is under
.build/Apple-first. Staging verifies the base image hash and signature,
checks the research assets, regenerates checksums, signs locally and runs
the WebKit save/reopen and PDF checks without network access. It refuses
to replace an existing app. To stage Standard separately, run
`bash Writer/package-offline.sh Standard --app` with the Standard RC2 image.
Only the Pro offline app was staged for this comparison. The prior RC2 DMGs
remain build 27. No installation or notarization was performed.

The offline Writer regression suite passed, including the 300-page fixture,
signed numbers and inline math, linked citation fixtures, tracked changes,
templates, export and reopen. This does not certify external Word or Zotero
desktop interoperability.
