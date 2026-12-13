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

## Zavrix 0.4.0 — 2026-12-11

- Renamed the bundle, executable, icon, menus, settings, assistant prompts and microphone permission text to Zavrix. The existing bundle identifier carries preferences forward.
- The floating assistant uses a transient utility panel excluded from window cycling. It hides the expanded transcript when the app deactivates. The original Atticus orb and header support native drag gestures with a four-point threshold. The compact and expanded forms share a saved top-left anchor.
- Fixed speech punctuation for “Quit, GitHub”. English generated audio for “Hey Zavrix, open GitHub and then open Notes” and “Hey Ion, open GitHub and then open Notes” both produced “open GitHub and then open notes.” Each test observed one wake callback and automatic submission after a pause. A speech fixture exposed Apple's “Hey, Savericks” transcription for the new name.
- The packaged WebKit test exercised all ten settings tabs, loading persisted wake, toggle mode and input choices, and changing another preference without clearing the wake switch. Native panel tests moved the compact and expanded orb 50 points horizontally and 10 vertically. The CLI dry run planned TextEdit. Finder creation, query, collision, move, Trash and undo passed. Node Spotify fixtures passed.
- Settings now binds controls to native preferences, lists input devices, accepts a custom wake name, and reports actual microphone status. The current session's recent requests stay in memory. Settings offers no agent runner or connected-account setup.
- A live launch showed Zavrix 0.4.0 and the system-default microphone in Voice & Sound. Enabling Wake word reached “Listening for ‘Hey Zavrix’”. A speaker-to-microphone time request was attempted. No time receipt was observed in this attempt.

## Zuno 0.5.0 · 2026-12-11

- Renamed the bundle and default wake phrase to Zuno. The legacy default Zavrix preference migrates to Zuno, existing custom phrases are preserved, and the bundle identifier stays the same.
- Replaced the audio-engine tap with the selected-input AVCaptureSession approach from Atticus. The previous reconnect message was tied to any audio-engine configuration notification. Recorder failures now use capture-session runtime errors.
- Added verified Accessibility minimize and restore actions. Local routing handles open, close or quit, and window commands before AI. The OpenAI-compatible provider accepts a base URL, model ID, and endpoint-scoped Keychain credential. Its optional app-action proposals are resolved locally and need approval before running.
- A dry run resolved “open GitHub” to `/Applications/GitHub Desktop.app`. The live CLI returned a verified launch receipt for that bundle. Generated “Hey Zuno, open GitHub and then open Notes” and “Hey Ion, open GitHub and then open Notes” audio resolved to the two expected typed launch steps.
- The generated test with a 1.4-second pause between “Hey Zuno” and “open Notes” yielded one Notes launch step. The Desktop checkout passed the command, overlay, Finder and Spotify fixture suites. The desktop bundle signature verified for both x86_64 and arm64.
- With the MacBook Air Microphone selected, the running Desktop build reached “Listening for ‘Hey Zuno’”. Playback of the phrase through the Mac’s current audio output produced no observable wake receipt.
- A user-spoken test updated the last-heard timestamp and submitted a request from the hardware microphone. The recorded transcript was “Go to ChatGPT.” and the browser planner requested a website address. The CLI GitHub launch and generated GitHub speech test above are separate checks.

## Zuno 0.6.0 · 2026-12-11

- Microphone readiness now waits for an audio buffer that the speech analyzer can accept. The capture watchdog detects a missing frame stream, and enabled wake monitoring retries automatically. Playback of spoken answers suspends wake recognition until speech ends.
- The hands-free final-result pause changed from 1.45 seconds plus 230 ms of trailing capture to 1.05 seconds. Partial results still get 1.4 seconds. The three generated speech fixtures passed. They covered a continuous Zuno request, the Ion alias, and a command with a 1.4-second pause after the wake phrase.
- Clover’s 110 ms Pip file is packaged and the preview control was exercised in Voice & Sound. The live Desktop build showed “Listening for ‘Hey Zuno’” with the MacBook Air Microphone, which now requires a delivered audio frame.
- The native screen-picker entry point opened in the running app. A generated image containing “Cobalt Lantern” returned that text through the on-device Vision path and encoded a valid JPEG. The command suite checked the vision request’s image attachment and WebKit tested the settings and overlay entry points.
- One live speaker playback produced the transcript “Hey, Zuno, what time is it?” and exposed a punctuation case that had routed to Apple Intelligence. A regression fixture now verifies that exact transcript produces the typed local clock action. Playback after the fix produced no observed clock receipt. The final build reached audio readiness in manual mode and returned to armed “Hey Zuno” mode after cancellation.
- The final Desktop bundle passed the full command, overlay, Finder and Spotify fixture suites. Its ad hoc signature verified across x86_64 and arm64.

## Zuno 0.6.1 · 2026-12-11

- The local wake listener accepts the configured name with an optional “Hey”. It requests fast partial results, word times, and alternative readings. A wake survives transcript revisions. Only the primary transcript supplies command text.
- Seven generated audio cases passed through the on-device analyzer and the typed planner. Each woke exactly once and submitted automatically. Samantha covered “Hey Zuno”, “Hey Ion”, and a pause after either “Hey Zuno” or “Zuno”. Samantha, Rishi and Daniel each passed “Zuno, open Notes”. Timed transcript fixtures also passed for a new call after background speech, a revised name after the cue, and conflicting commands in an alternative transcript.
- The running 0.6.1 Desktop build displayed both wake names after receiving microphone buffers. Speaker playback of the clock question produced no confirmed clock receipt.

## Zuno 0.6.2 · 2026-12-11

- Typed and spoken requests now share app-name aliases and a bounded edit-distance matcher over installed apps. The matcher counts adjacent letter swaps as a single edit, preserves exact-name priority, and reports ambiguous ties. Tests cover both reported spellings, a misspelled Terminal, a similarly named competitor, an exact-name override, and path and short-name rejection.
- The real local command path planned and launched Google Chrome and GitHub Desktop for “open chrime and then open geethub dekstop”, with a verified launch receipt for each app.
- All eight generated speech cases passed. The new on-device Rishi fixture returned “open Chrome and then open GeetHubDesktop.” and automatically produced the expected two typed launch steps in order.
- With MacBook Air Microphone selected, speaker playback of “Hey Zuno”, a pause, and “Open GitHub Desktop” produced “Open GitHub desktop.” and “GitHub Desktop is running.” in the live 0.6.2 overlay. A separate playback of “Zuno”, a pause, and “Open Chrome” advanced the last-heard timestamp, recorded “Open Chrome.” in Usage, and returned “Google Chrome is running.” An intervening continuous “Zuno, what time is it?” playback did not add a history entry. These acoustic checks used generated voices played through the Mac’s speakers.
- The Desktop build passed the command, WebKit, Finder and Spotify fixture suites and the README Search dry run. Its signature verified for x86_64 and arm64.

## Zuno 0.7.0 · 2026-12-11

- Added a dedicated on-device wake request with a 50-second renewal and bounded audio handoff to the selected command model. The existing eight generated SpeechAnalyzer regression fixtures passed.
- Downloaded and verified Clover’s Small Whisper model (190085487 bytes, SHA-256 ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb). The production audio conversion and whisper-cli path returned “Zuno, open notes.” from the generated Samantha recording. The model lives in Zuno’s Application Support folder.

## Zuno 0.7.1 · 2026-12-12

- A running build transcribed its Apple Intelligence reply and submitted the playback as another request. Zuno now holds an explicit microphone exclusion through synthesis completion and a 650 ms output tail. Superseded speech callbacks cannot reopen the microphone. Automated checks passed for completion, interruption, late callbacks and the grace-period boundary.
- In a live echo test, Apple Intelligence returned “Hey Zuno, what time is it” in response to a typed request. Zuno started speaking at 12:19:19, finished at 12:19:21, and armed its microphone after the tail. It recorded no second wake or voice submission from its reply.
- With Suggest app actions enabled, an OpenAI-compatible request can return either an answer or a typed proposal in one response. The localhost HTTP fixture returned the answer through one POST. Invalid action responses remain errors, and app proposals still require confirmation before execution.
- The first acoustic batch with the playback fix used eight generated phrases across three voices. Six woke and submitted, four routed to the local planner, and two were mistranscribed. One command included prior speech, and “Hey, Zulu, open Chrome.” included a second recognizer’s rendering of the wake name. The follow-up patch bounds the pre-roll and handles that spelling after wake. The word “Zulu” alone does not activate the assistant.
- The final source build passed all eight recorded speech fixtures plus the post-wake “Hey, Zulu” regression assertion. The command, WebKit, Finder, local-record, playback and Spotify suites and the Search dry run passed. The Desktop app signature verified for arm64 and x86_64. AppKit reported the running orb as an accessory app, and the orb’s right-click menu opened a separate Settings window with all tabs.
- On the final Desktop bundle, four generated speaker-to-microphone calls woke and submitted four requests. “Hey Zuno, open Chrome”, “Zuno” followed by a time request, and “Zuno, what day is it?” returned the expected local results. “Hey Zuno, open GitHub Desktop” woke, but the transcript was “open get a desktop” and no app matched.
- A second live playback regression on the final bundle returned “Hey Zuno, open Notes” from Apple Intelligence. Zuno spoke it, rearmed, and recorded no wake event or voice submission from the reply.

## Zuno 1.0.0 · 2026-12-12

- Rebased the active app on Clover revision 6a61800f0ce7f9aa47696c81ffae052e41605138. It uses Clover's native microphone capture, wake request, Apple Speech and Whisper engines, overlay, Settings, and Python worker. The prior source remains available as a separate legacy build.
- The reference checkout passed 39 upstream provider, dictation, and audio tests and skipped 14 with their normal environment guards. A staged-worker check resolved “GitHub”, “geethub dekstop” and “get a desktop” to GitHub Desktop and “chrime” to Google Chrome against the Mac's installed catalog.
- Live worker verification returned “Opened GitHub Desktop” from “open geethub dekstop”. AppKit confirmed the GitHub Desktop bundle was running. The initial Voice settings showed the Zuno wake name and all three Clover speech model choices. The native Settings version field was corrected to read the signed bundle version.
- The first hardware playback attempt armed the recognizer but did not produce a command. The Apple capture service reported a format assertion while setting the requested sample rate. The final compatibility patch lets the microphone deliver its native sample rate and uses Clover’s existing conversion in the speech path. Wake matching also checks the first two recognition alternatives for the rebranded name.
- The final Desktop bundle verified for both arm64 and x86_64. The upstream test selection ran 53 cases with 39 passing and 14 environment skips. The packaged worker resolved the three dry-run requests while preserving its signature. Matching fixtures verified both wake phrases, name boundaries, and the Zuno-specific phonetic variants. AppKit reported the final running process as an accessory app.
- Verified the final native Settings window displays Zuno 1.0.0, the enabled Zuno wake name, and Apple Speech, Dictation, and Whisper. Account & Access still showed both speech and microphone permissions as pending for the freshly signed binary. The acoustic retest timed out while waiting for the listener to arm, so end-to-end wake accuracy on this build remains unverified.

## Zuno 1.0.1 · 2026-12-12

- Restored Zuno’s original particle-ring artwork in the macOS app icon, menu bar, onboarding, Settings, and README. The Clover rendering and voice interaction remain active in the answer panel.
- Installed the universal build at `/Applications/Zuno.app`. Both slices passed strict signature verification. The first launch with the new Zuno signing identity requested Microphone and Speech Recognition. macOS recorded both grants and the app reported that the wake listener was armed.
- Removed the unconditional speech and microphone requests from the Clover app initializer. Zuno now asks when its wake listener is enabled, on first use of voice input, or from the permissions screen.
- The packaged app and offline command checks passed. The upstream selection ran 53 tests, with 39 passing and 14 environment skips.
- Installed a verification bundle with a different code directory hash and the same certificate-and-bundle-ID requirement. The wake listener armed immediately and macOS showed neither voice permission prompt. The original release bundle was then restored to Applications and armed again without prompts. The app's release executable and Info.plist match the workspace build.

## Zuno 1.0.2 · 2026-12-12

- macOS rejected the older Screen Recording code requirement while its privacy pane still displayed Zuno as enabled. The capture entry points now check the current macOS grant before starting. The screen worker no longer retries with `screencapture` after the native helper fails, and Allow Screen Recording opens the macOS privacy pane directly.
- Moved 34 generated Zuno, Zavrix, AION, and ION bundles into Trash, then cleared the final test build copy after installation. Spotlight found one bundle with Zuno’s identifier at `/Applications/Zuno.app`. The build and installer now clear their temporary rollback bundles after successful replacement.
- The installed universal build passed strict signature verification on arm64 and x86_64. The packaged screen worker passed the denied and successful capture fixtures. The upstream selection ran 53 tests with 39 passing and 14 environment skips. Dry runs resolved “open GitHub” and “open geethub dekstop” to GitHub Desktop, and “open chrime” to Google Chrome.
- After reinstall and relaunch with the same signing identity, both Zuno Settings and the macOS privacy service reported Screen Recording allowed. Settings also reported Microphone and Speech Recognition allowed, and the wake listener armed. The macOS log contained no new Zuno Screen Recording notification during the checks.
- The initial live window read stalled in Vision’s accurate model on macOS 27. The fast model read the Zuno Settings window twice in 0.85 and 0.78 seconds and recognized the Account & Access, Permissions, and sidebar labels in both runs.

## Zuno 1.1.0 · Native routing milestone

- Switched the primary build to the Swift planner, Atticus bridge and native executors. Both the packaged arm64 and x86_64 slices passed the installer's signature check. The installed process reported its dedicated on-device wake listener armed.
- ./scripts/test.sh passed command resolution, routing modes, invalid proposal rejection, WebKit submission and settings, drag behavior, temporary Finder operations and simulated Spotify playback checks. Dry runs of “open Search” and “bring up Search browser” resolved /Applications/Search.app. “open chrime and open geethub dekstop” resolved Chrome and GitHub Desktop in order.
- The last rebuild selected fast Vision OCR and passed packaging and installation. Live microphone accuracy, OCR, provider calls, live Finder selection and Spotify playback were not exercised in this milestone.
- The native adapter supports one reviewed AI app action. Multi-action AI plans, semantic classification, full Clover provider coverage, usage accounting and workflow learning remain pending.

## Zuno 2.0.0 · Native rebuild and routing

- Rebuilt from Swift sources with the existing Zuno signing requirement, logo, Atticus panel and Clover reference. The initial universal packaging, command and settings checks, WebKit overlay, temporary Finder tests and Spotify fixtures passed. Eight generated speech files passed transcription and typed target checks. These files do not measure the microphone wake rate.
- Added local paraphrase classification, two recent app references, named workflows, concurrent pairs of independent launches, and up to eight reviewed model proposals. Added screen selection cropping, provider profiles and token / cost accounting.
- First routing run on Apple M4 measured 180 warm requests per group. Direct p95 was 3.71 ms and paraphrase p95 was 2.83 ms with zero wrong targets. First request including registry load took 719.67 ms. Moved discovery to a background startup task. The final release also overlaps recognition renewals and checks the existing microphone authorization before requesting permission.

### Signed installation and idle inspection

- The signed 2.0.0 build matched the prior designated requirement. Installation, binary comparison, signature checks and launch passed. The dedicated listener armed. The only indexed bundle was /Applications/Zuno.app.
- ./scripts/test.sh, ./scripts/provider-test.sh and ./scripts/speech-test.sh passed. Provider transport used a loopback HTTP fixture with model discovery, JPEG messages, both response formats, Azure classic and metadata accounting. Dry runs resolved Search, GitHub, and the typo pair “chrime” and “geethub dekstop” correctly.
- A warm benchmark rerun measured direct p95 3.86 ms and paraphrase p95 3.43 ms. Idle inspection found continuous orb rendering. Changed the panel to settle after 2.2 seconds, deferred Settings initialization and batched the wake buffer cleanup.

### Voice path verification

- The first optimized installation armed with the keyword listener. A local synthesized “Hey Zuno, what time is it?” played through the Mac speakers did not produce a wake event. This differs from the eight passing file tests, which directly exercised the continuous on-device analyzer. Switched the default Apple Speech path to that analyzer and exposed both choices in Voice & Sound. Whisper still uses the separate keyword listener. Requested mono 16 kHz audio following the Clover reference.
- Reverse region dragging, bounds, aspect padding, crop-only OCR, JPEG and reset passed with a generated test frame. Idle measurements of the keyword build over 30 samples including three WebKit helpers gave median 3.30% CPU and 192.98 MiB summed RSS.

### Continuous on-device recognition

- The continuous build launched from Applications and logged an armed on-device listener. A second synthesized speaker-to-microphone check produced no wake event. The original eight file cases passed. A new 16 kHz real-time fixture for the same question correctly heard the wake word, then reported “what  time is it?” with two spaces. The planner rejected that transcript. Added horizontal whitespace normalization while retaining multiline input rejection.

- The 16 kHz time case passed after normalization. The new Rishi voice fixture produced “open  Geet Hub.”, which failed target resolution. Added “Geet Hub” and “Geet Hub Desktop” as explicit spoken aliases, with fixture coverage and the usual installed-app check.

### Release verification · 2026-12-12

- ./build.sh and ./scripts/install.sh completed separately. The launch was separate again. /Applications/Zuno.app reports 2.0.0, com.ruvp20.ion, Zuno Local Signing, x86_64 and arm64. Strict signature verification passed for both slices. A recursive diff with the staging bundle was empty. The installer placed the previous installation in Trash. The staging copy also went to Trash after the ZIP passed unzip -tq. The running process reported “Wake listener armed: Continuous Apple Speech · on device”.
- ./scripts/test.sh passed command resolution, context expiry and browser carryover, routine expansion, sequential and concurrent scheduling, approval plan decoding, provider payloads, orb drags, WebKit settings navigation and usage, temporary Finder operations, mocked Spotify playback, microphone exclusion, scheduled routine recurrence, crop-only Vision OCR and loopback provider HTTP. One intermediate run stopped because a source file changed during compilation. The final suite exited 0.
- ./scripts/speech-test.sh exited 0 with ten successful generated-audio cases. Two used real-time mono 16 kHz playback into the analyzer. “what  time is it?” produced a clock action and “open  Geet Hub.” produced GitHub Desktop. CLI dry runs resolved Search, GitHub, Geet Hub, and the compound “open chrime and open geethub dekstop” to the expected installed apps.
- ./scripts/benchmark.sh reported 180 direct requests at 2.91 ms median, 4.13 ms p95, and 180 paraphrases at 2.72 ms median, 3.19 ms p95. No routing or target errors. First direct request took 255.71 ms. The report in PERFORMANCE.md includes resource measurements and archive identity.
- Live limitations remain. Both speaker-to-microphone attempts lacked a wake event. No human wake rate has been established. Spotify playback with a logged-in account, live Finder selection, system screen-picking approval, external provider accounts, Intel execution, extended battery and thermal behavior remain unverified. The typed workflow scheduler overlaps independent launches only. Context is bounded and local classification uses fixed phrase features. The app does not implement upstream streaming, provider tool loops or generalized workflow inference.
- Final idle sample with the on-device listener and three WebKit helpers measured 4.95% median CPU and 190.87 MiB median summed RSS over 30 readings. Both targets remain open. Spotlight and a scan of accessible directories under Applications and the user home returned only /Applications/Zuno.app. The scan reported 545 permission errors in protected locations. One Zuno process was running.

## Zuno 2.1.0 · Wake, idle panel and Spotify routing · 2026-12-12

- The previous installed build recorded two wake events near the reported issue, with one submission. This does not establish first-call accuracy. The new compact orb is a native draggable panel using the Zuno image. Chat loads on demand and releases after folding with no draft. The overlay uses Clover's composer and transcript styling.
- Added a 400 ms microphone pre-roll, 80 ms batches and a quiet-input gate on the continuous path, with uninterrupted audio after activation. Added longer end-of-speech windows for unfinished clauses and a shortcut to interrupt a running request.
- The command executable passed six Karan Aujla workflow variants and an unrelated-page preservation case. Planning still resolves the entire request first. Execution omits a redundant Spotify homepage immediately before a search in the same browser.
- The first 16 kHz Rishi fixture for "Hey Zuno, open Chrome and [pause] go to Spotify and play Karan Aujla" timed out before activation. Diagnostic replay of the generated audio showed Apple Speech consistently returned "Hey Uno". Added the greeting variant and a negative case for bare Uno. Replaying the exact audio produced “open Chrome  and Go  to Spotify and play Karan Aujla.” and passed the ordered Chrome and artist action assertions.

### 13 December · Live voice check and response timing

- On the installed 2.1 build the user tried both wake calls and confirmed correct answers. Logs and the panel showed two separate local clock completions, spoken replies, microphone suspension during each reply and rearming. Detection to submission took 3.640 s and 4.635 s, including speech. The old combined launch receipt could show two successes beside a failure. Switched to typed per-launch outcomes with ordered success and partial-error tests.
- In real-time 16 kHz audio replay, the initial time / GitHub / Spotify fixtures woke at 2209 / 4187 / 2119 ms from file start and submitted at 4075 / 4988 / 8080 ms. Apple Speech held "Zo open" until finalizing as "Zuno". Added a cue-only hint for these partials, early cue dispatch before WebKit, recognizer preparation, 40 ms audio blocks and silence-aware endpointing. A shorter initial pause policy cut the Spotify test off mid-sentence. The updated policy rechecks audio activity and preserves longer continuation pauses.

- ./build.sh, ./scripts/test.sh, ./scripts/speech-test.sh and ./scripts/benchmark.sh succeeded. The suite exercised typed parallel outcomes, direct artist routing, mock Spotify, WebKit history restoration, native drag, Finder, provider and screen fixtures. All eight source-rate transcription tests and three capture-speed cases passed. An intermediate test that supplied microphone pre-roll before a different sample rate misrecognized the legacy Ion clip. Source-rate tests now use the direct transcriber, while 16 kHz tests run the actual microphone buffering path. Dry runs resolved Search and the Chrome/GitHub typo pair. Warm planning was correct in all 360 timed cases.
- Installed via ./scripts/install.sh and launched independently. The installed 2.1.0 app matched the staged files recursively. Both arm64 and x86_64 passed strict signature verification. The archive passed unzip -tq. Thirty one-second readings with only the compact logo and wake active measured 3.90% median CPU and 88.36 MiB median RSS. See PERFORMANCE.md for measurement boundaries.

### 13 December · Repeated address and local routing

- The user’s new microphone test produced a cue at 12:02:10.878, a confirmed wake at 12:02:12.796, submission at 12:02:17.611 and an Apple Intelligence answer rather than an action. The leading “Zuno,” could survive a speech revision and pass through to the answer provider. The typed command without the name opened Spotify results in 1.04 seconds but the Chrome adapter reported automation unavailable.
- Removed the repeated leading address from continuous recognition and shared request normalization. Added local routing assertions for the reported sentence, the repeated name and the joined artist spelling. Distinguish Chrome permission denial from other adapter failures. In separate 16 kHz tests with two seconds of silence after the name, the first signal occurred at 1558 ms (Hey Zuno) and 1475 ms (Zuno) from stream start, before the question began. Both produced one clock plan.

- The routing fix passed ./scripts/test.sh and all 13 speech fixtures. In the installed app, entering the exact sentence including “Zuno,” opened Chrome and Spotify search in 0.80 s. The Chrome adapter returned error 12. The browser showed the correct artist result and an accessible Play button. Added a native fallback for the selected Spotify search page using an existing Accessibility grant and matching the artist name, link, row and control before acting.

### 13 December · Installed artist playback

- After correcting the web link role to AXLink, ./build.sh succeeded for x86_64 and arm64. ./scripts/test.sh passed including positive and negative Spotify artist URL checks. The README dry runs resolved Search and the Chrome/GitHub typo pair. The routing benchmark reported 180/180 direct and 180/180 paraphrased requests correct with p95 4.59 ms and 4.58 ms. The speech suite passed eight source-rate and five 16 kHz capture-speed cases.
- ./scripts/install.sh completed and the app launched separately. Recursive diff matched the stage. Strict verification passed both architectures with Zuno Local Signing. The archive passed unzip -tq. The installed app handled the exact typed sentence “Zuno, open Chrome, go to Spotify and play Karan Aujla.” via Local commands. Playback of Ashke was verified by artist credit, Pause control and advancing position. Chrome showed the same song and artist. Elapsed time in Zuno was 6.03 seconds. The microphone paused for spoken output and rearmed. No Chrome security setting changed. Pause, resume and next via the scripting bridge were not tested live.

- Final physical microphone check confirmed by the user. A single cue was requested at 12:08:58.686, the wake was confirmed at 12:08:58.736 and the command was submitted at 12:09:03.829. The time from the start of the spoken wake word to cue is unknown. Local validation finished at 12:09:04.051 with two actions. The command completed at 12:09:09.201 (5.37 s from submission). Zuno reported Ashke by Karan Aujla. Spotify in Chrome independently showed Ashke, the Pause control and progression from 0:07 to 0:10. Speech output suspended the microphone. Listening resumed at 12:09:14.046.

- Added the double-address recording as a permanent regression test. Final ./scripts/speech-test.sh exited 0 for 14/14 generated recordings. The repeated call gave one wake at 1415 ms and submission at 8003 ms from stream start with the expected Chrome and artist steps. The unpacked release ZIP passed strict signature checks and matched the running app recursively. Moved staging and archive-check copies to Trash, leaving /Applications/Zuno.app as the only indexed bundle for this identity.

### 13 December · Zuno 2.2 media and routing

- Added typed Spotify transport controls, recognition during continuous audio and a distinct YouTube plan. The first command tests passed. The overlay test ran before its build artifact existed and stopped with file error 260. Running .build/overlay-test after ./build.sh completed passed. The 14 existing speech fixtures passed.
- Installed the media build. Initial typed resume and skip attempts timed out without a verified change. A live microphone test then produced two local receipts. Resume verified Ashke in 2.08 seconds and skip verified For A Reason in 2.47 seconds. The user confirmed the controls worked. The listener rearmed after both. No separate spoken pause receipt was observed in this run.
- Entering “Open Chrome youtube.com and play Ashke by Karan Aujla.” selected the corresponding Ashke music video and reported playback in 5.91 seconds. Chrome showed the correct heading, Pause button and a playhead moving from 0 to 2 seconds. Paused the test at 9 seconds.
- The installed Swift toolchain lacked the Generable macro plugin. Using a dynamic Foundation Models schema instead, an on-device test mapped “put Spotify on hold” to pause and a conversational Chrome and swift.org request to two validated actions. An explanation question produced no actions.

- The next installed build verified “Resume Spotify” with Chrome initially on YouTube in 2.19 seconds. The local model proposed “Pause Spotify” for “I’d like you to put Spotify on hold for a moment”. The review appeared while the player continued to advance. This test stopped before the review outcome was verified.
- Fixed the synthetic tab’s JavaScript property setter after the new select test failed with “t.url is not a function”. The full test script then passed, including native planner validation, rejecting ungrounded targets, unsupported actions and excess steps. Added “stop the music”, bare Spotify web fallback, and Search browser carryover based on the installed app’s recent failures. The speech log included 17 transcripts, including pause, resume and skip with synthesized backing chords.

- ./scripts/test.sh passed including stop vs cancel, web fallback, exact Search and YouTube routing, and on-device validation. ./scripts/speech-test.sh exited 0 with 17/17 recordings. With continuous synthetic backing chords, pause, resume and skip submitted at 3211, 3287 and 4351 ms from clip start respectively. README dry runs resolved Search, Google Chrome and GitHub Desktop. The benchmark reported 180/180 direct and 180/180 paraphrased plans correct, with 5.94 and 4.83 ms p95.
- On the next installation, the on-device review again proposed Pause Spotify. Execution reported no accessible player. The compound Diljit Dosanjh test opened the correct results but could not find the artist button in seven seconds. Chrome showed the row on subsequent inspection. Requested web accessibility from Chromium explicitly and added bounded lookup retries before sending a single player action.

### Zuno 2.2.0 release verification

- ./build.sh and ./scripts/install.sh succeeded separately, then the app launched from Applications. The final ./scripts/test.sh exited 0. The installed bundle and extracted ZIP both matched the staged build and passed strict signature verification for arm64 and x86_64. The local signing identity stayed Zuno Local Signing. The staging copies went to Trash. The ZIP SHA-256 is 90895cac63cb94ffd07f59b6baa36167e716a12d023a10f4c3eece216cc43943.
- The installed app accepted “Open Spotify and play Diljit Dosanjh then pause Spotify” with no desktop Spotify app. Chrome showed POKITO by Daddy Yankee and Diljit Dosanjh at 0:00 with the Pause control, followed by 0:01 with the Play control. Zuno confirmed playback and pause in 5.97 seconds and showed listening again. No live cloud request was sent. The Search-browser fix was tested in the planner. The end-to-end YouTube check used Google Chrome.
