# Ryzomatic Desktop 0.10.0, Apple-first build 28

See the [follow-up candidate](ACCEPTANCE-BUILD28-REVISION.md) for the
retrieval, refusal and Qwen fixes. The images below remain the original build.

**Test builds only.** Both offline arm64 disk images passed packaging and
signature checks. Do not promote: the Pro Qwen proofreading regression
persists, real-paper answer accuracy is low, and Apple-assisted strict
verification accepted two more unanswerable questions than verification
without a draft. Retain Llama, Qwen and the independent research engines.
No P1 files, application inference logic, model weights or confidence
thresholds were changed for this evaluation.

## Real-paper comparison

Source: [Dasigi et al., QASPER](https://aclanthology.org/2021.naacl-main.365/),
[v0.3 test data](https://qasper-dataset.s3.us-west-2.amazonaws.com/qasper-test-and-evaluator-v0.3.tgz).
This is a custom English NLP paper subset, not the official QASPER score.
The archive has also been used in earlier research experiments; this is not
a previously unseen independent academic corpus.

One question per paper, 64 distinct papers, at least two annotations each:
32 with an exact single span agreed by at least two annotators and no
unanswerable vote; 32 unanimously unanswerable. Deterministic ID-based
selection, fixed input and label checksums before inference. The Swift
runner receives questions and paragraphs, not references. For each question,
the app's BM25 ranks the abstract and full text of the target paper. The
packaged cross-encoder reranks the first 10 paragraph candidates (up to
1,200 characters each); all runs used identical top-three paragraph IDs.
IDs here are paragraph positions, not PDF pages. This tests text retrieval,
not PDF layout, OCR, library-wide document choice or PDF citation offsets.

| Path | Exact /32 | Answered /32 | Abstained /32 | False accepts /32 |
| --- | ---: | ---: | ---: | ---: |
| Apple proposal | 3 | 14 | 20 | 12 |
| Llama 3.2 1B proposal | 0 | 3 | 31 | 1 |
| Qwen 3 8B proposal | 6 | 17 | 28 | 4 |
| Pro strict, no generator | 7 | 13 | 29 | 3 |
| Pro strict + Apple | 7 | 14 | 27 | 5 |
| Pro strict + Llama | 7 | 14 | 29 | 3 |
| Pro strict + Qwen | 8 | 15 | 29 | 3 |

Exact and answered refer to the answerable half. Abstentions and false
accepts refer to the unanswerable half. Exact requires a matching annotated
span after whitespace normalization and literal support in the returned
paragraph. A literal match does not prove entailment. Proposals are already
filtered to verbatim spans; missing spans count as abstentions. Strict
Academic Mode 3.0 Preview runs its own preflight, draft and verifier; it is
not postprocessing the recorded proposal. No inference errors or unanchored
returned spans. Qwen's complete 64-row rerun reproduced all answers, source
IDs and abstentions, excluding timing. The initial shell wrapper had errored
after producing its final row while that wrapper was being edited.

Only **20 of 32** correct spans appeared in the retrieved passages. Inspect
retrieval misses before attributing all errors to the generator. All four
strict runs accepted unsupported answers on 1909.06708, 1908.08917 and
2001.11316. Apple additionally accepted 1910.12477 and 1909.04242. Qwen
added an exact match on 1611.04234. Review these against the source and the
annotations before changing the verifier. Do not infer a statistically
reliable model ranking from one or two cases.

## Writer

Another 16 papers, disjoint from the 64 above. For each, test an original
abstract sentence and a copy with one introduced subject-verb agreement
error after "we". The target in both cases is the original exact text.
This is controlled correction, not a human rating of general prose quality.

| Provider | Original unchanged /16 | Edited copy restored /16 |
| --- | ---: | ---: |
| Apple Intelligence | 11 | 11 |
| Llama 3.2 1B | 12 | 5 |
| Qwen 3 8B | 16 | 15 |

All returned suggestions. The separate packaged proofreading check passed
on Llama in both editions. Qwen again retained "experiments was" instead of
"experiments were"; the Pro image test exits nonzero on this assertion.
The result was not waived or converted to a pass. Apple reproduced 10/10
synthetic proofreading edits and 5/5 markers; an incomplete comparison
fell back to both original quotations. Apple plus the verifier, and the
verifier alone, each reproduced 8/8 positives and 8/8 abstentions on the
synthetic controls. See [the initial control definitions](ACCEPTANCE-APPLE.md).

Offline Writer tests passed: 300 pages/43,504 words, tracked typing,
saved revisions, templates, signed numbers, equation structures, linked
Zotero fixtures, CSL, comments, captions, cross-references, WebKit reopen
and PDF text checks. The test does not certify live Word or Zotero plug-in
interoperability. The [manual release checks](ACCEPTANCE-0.10.0.md) remain.

## BYO

Imported a third-party [SmolLM2 135M Instruct Q4_K_M GGUF](https://huggingface.co/bartowski/SmolLM2-135M-Instruct-GGUF)
into a disposable APFS clone of the model cache. Verified inventory, nonempty
inference through private and BYO localhost clients on a nondefault port,
duplicate and invalid-header rejection, forbidden external deletion, private
removal, and exact restoration of the model list. Both clients targeted
the same test Ollama process. No user's server, private library, cloud
provider or external installation was used. The test model is not bundled.
Apple required normal access to macOS model services. The verifier-only
and WebKit checks denied networking; local model servers permitted loopback.

## DMGs

Both images in `.build` passed hdiutil verification, strict ad-hoc signature
verification, build number and arm64 checks, signed binary and web-asset
comparisons, pinned scientific model checks and read-only mounted WebKit
tests. Both packaged citation adapters passed the Zotero fixture and APA,
MLA, Chicago author-date and IEEE rendering. Pro uses the already signed
build 28 app's changed files and verifies the full read-only result. No
older DMG was replaced. No notarization, publishing or installation.

SHA-256:

    aa14179111d8fdc81db81faaaade61656fe698b701b2d677bc0483d855d852b8  Ryzomatic-0.10.0-Standard-arm64-offline-b28.dmg
    ae907dcddb97cafa1dce5401999e855d0def0c24c3ec6204ad76d3a28d480c08  Ryzomatic-0.10.0-Research-Pro-arm64-offline-b28.dmg

## Reproduce

Use the same machine and SDK, the pinned RC2 images and a clean build
output directory. From desktop/macos, put the linked QASPER archive at
`Writer/evaluation/qasper-test.tgz` and the [pinned GGUF](https://huggingface.co/bartowski/SmolLM2-135M-Instruct-GGUF/resolve/09816acd5d99df7be770d85ea30822623dab342c/SmolLM2-135M-Instruct-Q4_K_M.gguf)
at `Writer/evaluation/byo.gguf`. Both are hash-checked. Evaluations produce
local, ignored files. Packaging refuses to replace existing artifacts.

    bash build.sh
    bash Writer/test.sh
    bash Writer/package-offline.sh Research-Pro --app
    bash Writer/compare.sh checks
    bash Writer/compare.sh apple
    bash Writer/compare.sh verifier
    bash Writer/compare.sh apple-strict
    node Writer/papers.mjs
    node Writer/papers.mjs --edits
    bash Writer/compare.sh papers byo verifier apple llama qwen
    node Writer/papers.mjs verifier apple llama qwen
    bash Writer/compare.sh papers edits-apple edits-llama edits-qwen
    bash Writer/package-offline.sh Standard --dmg
    bash Writer/package-offline.sh Research-Pro --dmg
    node Writer/test-image.mjs Standard --build28
    node Writer/test-image.mjs Research-Pro --build28 --compare
    node Writer/test-image.mjs Research-Pro --build28

The last test is expected to expose the open Qwen regression on this build.
