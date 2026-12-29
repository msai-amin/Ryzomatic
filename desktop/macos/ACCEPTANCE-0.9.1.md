# Ryzomatic 0.9.1 (build 12) acceptance

Apple M5 Pro, arm64. Local candidate builds, ad-hoc signed, not notarized.
These tests use synthetic libraries. No personal library was migrated.

| Criterion | Result | Evidence |
| --- | --- | --- |
| Zero known critical bugs | Not certified | No blocking failure in completed automated checks. Manual coverage remains. |
| 100% offline core coverage | Partial | Both mounted suites exited 0 with network outbound restricted to localhost and Unix sockets. Interactive flows were not exhaustively tested. |
| Startup under 3 seconds | Pass for first window | Standard 0.86 s, Pro 1.08 s, one fresh disposable home per edition. First window is not model readiness. |
| 1,000+ documents | Pass | 1,000 one-page text fixtures, two runs. Cold 6.12/5.98 s, cached 0.35/0.36 s, search 12.75/12.79 ms. Not a scanned book benchmark. |
| Fixture citations 100% traceable | Pass | Two prompts for each bundled generation model. Standard Llama 2/2; Pro Llama 2/2 and Qwen 2/2, all correct with exact supplied book, page and passage. Resumed agent reports also checked five returned passages per edition. |
| Backup restoration 100% | Pass | 1,000/1,000 document bytes matched in each run, metadata equal. Tampered restore rejected. Interrupted index recovered. |
| Automated regressions | Pass for suites run | Both mounted offline suites, acceptance, layout, first-window and strict signature tests passed. |

## Scope

- Both DMGs verified by hdiutil; both app signatures passed strict arm64 verification.
  Standard verified 5,815 resource checksums and Pro 5,822. A damaged mock model
  cache was rejected and repaired without altering an unrelated import.
- Ollama detected Metal on this host. Identical two-question runs took 0.71 s
  (Standard Llama), 1.37 s (Pro Llama), 5.56 s (Pro Qwen). These include model
  load state. No before/after inference speedup or power reduction is asserted.
- Six precision fixtures covered signed percentages, changed values, direct quotes
  and opposite findings. Matching a supplied excerpt is not proof of entailment.
- The first speech assertion was corrected to compare words independent of repeated
  whitespace. Both subsequent acceptance runs passed.
- The offline suite covered OCR, graph export, research resumption, citation formats,
  Zotero fixtures, manuscript export, model management, multi-voice audio, Piper,
  Kokoro, page transitions and audiobook cancellation. No external service was used.
- Native rendering tests used a synthetic library at 1020x640 light, 1320x830 dark,
  and 1440x900 light. Pixel sampling checked nonblank views, not visual correctness.
  macOS Accessibility automation was not authorized. VoiceOver, keyboard traversal,
  sheet layout, interactive setup/repair and queue behavior still need manual tests.
- Upgrade coverage is a legacy metadata fixture, not a production migration.
  A large real-world PDF library, sustained battery/thermal behavior, and signed
  distribution require further testing.

## Reproduction

Build the smoke executable as in README.md. Run it with --acceptance, then
use the mounted resources for each edition and run:

    env PATH=/usr/bin:/bin /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))' "$testdir/smoke" --offline

Run swift LaunchCheck.swift with the app path as argument. For LayoutCheck.swift
compile with -D LAYOUT_CHECK and the app sources listed in build.sh, excluding
the smoke and launch drivers. Set HOME and CFFIXED_USER_HOME to the same fresh
empty temporary directory for the layout test.
