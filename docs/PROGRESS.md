# Development checkpoint

The first local command slice parses an app-open request, resolves the target
from installed bundles, and uses AppKit for launch and verification. The JSON
receipt contains the skill, target file URL, and status. The CLI has no
upstream runtime, telemetry, updater, model, or provider dependency.

## Verification

Host reported Apple Silicon, macOS 27.2.1, and Swift 6.4.2.

- README build command passed with a macOS 26 deployment target.
- Dry runs of `open Search` and `bring up Search browser` both resolved
  the installed Search bundle. `open Safari` resolved Safari through the
  system Cryptex.
- Dry runs of `search for Safari` and `open /bin/sh` returned errors.
- `open TextEdit` returned a verified launch receipt outside the tool sandbox.
  The sandboxed attempt failed with a macOS launch error.
- Pinned Atticus type-checked at the macOS 26 deployment target with warnings.
  Its scratch-config and onboarding suite reported 22 cases with one skip:
  `CLANG_MODULE_CACHE_PATH=<scratch>/swift-cache python3 -m unittest tests.test_00_config tests.test_onboarding_copy`.
- Pinned Clover `python3 -m unittest tests.test_engine` passed 16 tests
  with loopback enabled for its mock HTTP server.

## Pending

Atticus runtime build and visual baseline, voice input, and overlay integration
are pending. The typed launch slice has no separate approval engine, compound
planner, app aliases, file skills, Spotify integration, or provider adapter yet.
Live launch was verified for TextEdit. Search and Safari were tested in dry-run
mode. Connect the Atticus submission bridge only after disabling inherited
execution, updater, and telemetry paths.

## ION 0.1 development build · 2026-12-11

This milestone supersedes the CLI-only checkpoint above. The app uses an
AppKit application delegate, one reusable assistant window and one lazily
created Settings window. Launch Services and the application entry point
guard against duplicate launches. The WebKit bridge only processes the main
frame of the bundled overlay. It renders answers through textContent.

The voice path uses on-device SFSpeechRecognizer. Only final results can
submit a command. The app holds an early final until the global shortcut is
released. The app catalog runs off the main actor with a 60-second cache.
All requested targets must resolve before launch. The executor checks returned
bundle paths and reuses running applications. The assistant reports partial
completion if a later app fails. Apple Foundation Models and optional Ollama
can return text only. Web search requires a service selection.

### Checks

- Built on macOS 27.2.1 arm64 with Swift 6.4.2, targeting macOS 26.
  The app occupied 1.4 MiB on disk as reported by du, excluding system models.
  Verified the Info.plist and ad hoc signature using plutil and codesign.
- Live UI checks on the initial build showed the animated overlay, a local
  time answer, an Apple Intelligence response and a single Settings window
  after repeated Command-comma. NSRunningApplication reported one ION
  process with regular activation. The system switcher was not visually inspected.
- The final build passed ./scripts/test.sh including Search paraphrases,
  name collisions, compound validation, deduplication, search escaping,
  provider parsing, TextEdit dry run, packaged WebKit startup, compact
  size, untrusted answer text and command submission.
- A voice attempt produced no final speech. Verify microphone input,
  hold/release timing and recognition with spoken commands on the final
  build. Live Ollama, search navigation, simultaneous cold launches and
  macOS 26 hardware compatibility remain unverified.
- The overlay pauses drawing when occluded and uses a lower idle frame rate.
  RAM, energy and latency have not been benchmarked. Multi-step file, media
  and window skills, saved workflows, semantic routing and release signing
  remain pending.
