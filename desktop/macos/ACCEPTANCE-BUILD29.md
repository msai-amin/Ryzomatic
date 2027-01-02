# Research Pro 0.10.0 build 29: local model discovery

Apple Silicon, ad-hoc signed, not notarized. This is a local test build.
M7 is still experimental. No P1 integration or new scientific accuracy claim.

- `.build/Ryzomatic-0.10.0-Research-Pro-arm64-apple-first-b29.dmg`: 1,770,977,026 bytes.
- SHA-256: `19e05bdabc87c7acf1ad8ad09483deda49e53a12a03fc9f1be4a5f71d456a54c`.
- Executable SHA-256: `b88fb310bf65f30dcedf0561e1165d76c668761747f1258121bfcc174a59127c`.
- No packaged Ollama manifests, model blobs, GGUF or safetensors. The private
  GGUF runtime, speech engines, cross-encoder, independent scientific readers,
  Manim and document tools remain. Existing caches are neither purged nor
  copied into the app. Keep the original revision 48 DMG for rollback.

Automatic prefers an available Apple system model. Otherwise it checks
running Ollama and LM Studio loopback servers (defaults 11434 and 1234),
then the private library. A specific provider remains selected even when
unavailable. A refused prompt is not rerouted. The user is responsible for
configuring third-party servers to keep processing local. LM Studio needs its
[native model list](https://lmstudio.ai/docs/developer/rest/list) and
[structured chat output](https://lmstudio.ai/docs/developer/openai-compat/structured-output)
without API authentication on loopback. No external service is started by discovery.

## Results

- Apple Intelligence answered a synthetic question. Without Apple, the running
  LM Studio inventory yielded four chat models. No real manuscript or chat
  request was sent to that server. LM Studio chat schema and citation retention
  passed against a loopback fixture, not live LM Studio generation.
- Ollama discovery priority, exclusion of remote and embedding entries, and
  explicit choices passed controlled tests. No external Ollama was running.
  A private temporary store started empty and passed GGUF import, inference
  and removal with internet access denied.
- Offline Writer, 300-page DOCX, native WebKit, PDF, menu, citations, math,
  six Kokoro language samples, streaming, Piper and audiobook checks passed.
  The pinned verifier checks passed, with 8/8 sourced controls and 8/8 required
  abstentions. This does not supersede revision 48's fresh-paper M7 failure.
- Mounted image verification, strict signature and installed app checks passed.
  Both isolated offline launches opened and closed without fallback. The live
  library, cache and preference file snapshot matched before and after.

## Repeat

From desktop/macos, with the pinned build 28 revision 48 DMG and local tools:

    bash build.sh
    bash Writer/test.sh
    bash Writer/package-local.sh

The packaging script refuses to overwrite an existing DMG. For provider
tests, use the Swift core source list in Writer/test.sh, replacing
Writer/ProjectTest.swift with Writer/ProviderTest.swift. Compile into a
temporary directory and link its Offline entry to the build 29 app's
Contents/Resources/Offline directory. With the binary path in TEST:

    node Writer/test-providers.mjs "$TEST"
    "$TEST" private Writer/evaluation/byo.gguf
    "$TEST" live

The first two tests need loopback access only. The live test requires
Apple model services and a running local server for the fallback check.
