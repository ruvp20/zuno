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

## ION 0.2 development build · 2026-12-11

- Universal macOS development app built and ad hoc signed. The signature
  verified across both slices. lipo reported x86_64 and arm64. Verified the
  live graphical app on the local arm64 Mac. Windows and Linux app-launch
  adapters have source implementations for the CLI and need target-system
  build and runtime validation.
- The new SpeechAnalyzer pipeline passed the offline English audio fixture
  from scripts/speech-test.sh. Apple recognized “K Ion” at the beginning of
  the synthesized phrase, so the wake parser accepts that spelling as well
  as “Hey ION” and “Hey I on”. The finalized command was “open GitHub, and
  then open notes.” Physical-microphone testing, wake false-positive rates
  and idle microphone energy use remain pending.
- scripts/test.sh passed ordered and implicit app lists, app aliases,
  ambiguous matches, browser routing, window-plan fixtures and packaged
  WebKit tests. A dry run resolved GitHub Desktop, Terminal and Search
  from the local Mac. The live app executed “Open GitHub and then open
  TextEdit” and displayed two successful launch receipts.
- Inspected the rendered spatial orb and sidebar Settings in the live build.
  About and the Settings sidebar display the detected host platform.
- The supported compound planner covers app launch, browser page/search,
  left/right window placement, time and date. The Spotify web handoff can
  be planned in a named browser. Playback and account-dependent verification,
  Finder actions, and full workflow coverage from the master spec are pending.
  Window placement was verified at the planning layer and needs an app
  with Accessibility permission for the live check.
- Ran the Intel CLI slice under Rosetta outside the sandbox. It reported
  “macOS · Apple silicon (Rosetta)”, and sysctl.proc_translated returned 1.
  A physical Intel Mac was unavailable.

## AION 0.3 development build · 2026-12-11

- Renamed the app bundle, executable, menus and visible product text to AION.
  Retained the bundle identifier so existing preferences stay available.
  Built and opened dist/AION.app. Both x86_64 and arm64 are present in the
  ad hoc signed binary.
- Restored the pinned Atticus overlay, orb and complete Settings navigation.
  Verified the original assets in WebKit and inspected the running overlay
  plus General and Voice & Sound. AION connects supported controls through
  a restricted bridge. Upstream-only services appear with disabled controls.
- Live request “Open Calculator then quit it” returned separate launch and
  verified quit receipts. “Open Chrome and go to spotify.com” returned the
  native Chrome page handoff. The full Spotify request opened Chrome and sent
  Drake results to Chrome, then reported that Chrome automation was unavailable.
  No actual playback was verified. The Spotify adapter fixtures cover tab
  reuse, exact artist matching, signed-out handling, playback-button activation
  and the displayed track metadata. Live control also depends on Spotify
  sign-in and Chrome's JavaScript from Apple Events option.
- scripts/test.sh passed command planning, the packaged overlay and all
  Settings tabs. Generated temporary files verified folder creation, PDF
  listing, destination collision protection, move, Trash and both restores
  via the production Finder executor. Reading a live Finder selection still
  needs the macOS Automation grant for this app.
- scripts/speech-test.sh passed with the synthesized “Hey Ion” audio. The app
  accepts “Hey AION” and keeps the older pronunciation. A physical microphone
  and spoken phrase remain needed for the live wake-word check. The app was
  left open to the Wake word control.
