# Upstream provenance

Reference clones were fetched on 2026-12-10. The app packages the notices
in its Resources/licenses directory. Settings opens that directory.

- [Atticus, b2b8fc5a2356e97a725f7a38ece09d7b5ad046f9](https://github.com/SaarthurR/atticus-mac/tree/b2b8fc5a2356e97a725f7a38ece09d7b5ad046f9).
  MIT, copyright 2026 SaarthurR. Copied ui/orbs.js and ui/tokens.css.
  Adapted the card, header, composer, microphone, timing and orb integration
  from ui/ui.html. Sources/App.swift adapts the WebKit resource loader and
  dark HUD material in Atticus.swift. ION uses a regular application window,
  a restricted message handler, a smaller control set and native Settings.
  The app icon is generated separately by scripts/icon.swift.
  See licenses/Atticus.txt, licenses/Plip.txt and licenses/thinking-orbs.txt.
- [Clover, 6a61800f0ce7f9aa47696c81ffae052e41605138](https://github.com/joinhackyard/clover/tree/6a61800f0ce7f9aa47696c81ffae052e41605138).
  MIT, copyright 2026 Hackyard. Sources/Intelligence.swift adapts the Ollama
  preset, text message normalization, chat payload and whole-response handling
  from clover_engine.py to Swift URLSession. It uses one loopback endpoint,
  rejects redirects and ignores tool calls. See licenses/Clover.txt and
  licenses/Clover-notices.md.

Review changes against these pins before upgrading. Run the packaged overlay
test and command fixtures after replacing assets or changing provider parsing.

## AION 0.3 interface

The pinned Atticus ui.html, settings.html, i18n.js, orbs.js and tokens.css
are copied byte-for-byte. The native loader injects the licensed assets,
the AION product name, a restrictive content policy, and separate bridge
scripts. The original settings navigation, panels and orb modes are used.
Unported services have disabled controls. The bridge accepts only AION's
supported actions and settings. The original shell, agent runner,
credentials, updater and login items are not shipped.

Zavrix 0.4 retains the same five pinned UI assets, their licenses and the restricted native bridge. Its overlay is an AppKit utility panel. Its Settings window uses the Atticus tabs with native bindings for Zavrix's local capabilities.

Zuno 0.5 adapts the selected-device AVCaptureSession approach and PCM buffer
conversion from `Atticus.swift` at [73822cb2](https://github.com/SaarthurR/atticus-mac/tree/73822cb07b2c3404e2e6876d659a27f49f4005b4)
into `Sources/MicrophoneCapture.swift`. The pinned web assets and MIT notices
continue to ship. Clover at `6a61800f0ce7f9aa47696c81ffae052e41605138` served as
a reference for the configurable OpenAI-compatible request format. Zuno
routes proposed actions through its own app resolver and confirmation dialog.

Zuno 0.6 packages Clover’s original `ui/sounds/Pip.wav` from
`6a61800f0ce7f9aa47696c81ffae052e41605138` as `Resources/Pip.wav`. The
existing Clover MIT notice ships with it. Its optional window-sharing setting
follows Atticus’s `applySharing` approach from `73822cb07b2c3404e2e6876d659a27f49f4005b4`.

Zuno 0.7 uses Clover's pinned on-device SFSpeechRecognizer wake configuration, partial results and 50-second renewal, with a Zuno audio buffer for continuous commands. The Whisper catalog, hashes, download management and WAV encoding in Sources/Whisper.swift are adapted from the same Clover.swift revision. Inference uses the local whisper-cli executable with fixed arguments. The Settings bridge retains the pinned Atticus sidebar, styles and translations and renders Zuno controls. No upstream personal configuration is imported.

## Zuno 1.0

The active macOS build stages the runtime, native source, original UI and
sound assets from `vendor/clover` at
`6a61800f0ce7f9aa47696c81ffae052e41605138`. The Clover source and its MIT
license and third-party notices are preserved byte-for-byte. The build-time
patches live in `scripts/stage-clover.py`. They cover the Zuno identity and
wake-name variants, app name aliases, isolated config and notification names,
and explicit login and release controls.

## Zuno 2.0

The release uses the Swift sources, Atticus spatial orb and restricted bridge,
with colors adapted from Clover's ui/ui.html and ui/settings.html. ProviderProfile
and Intelligence adapt Clover's chat and messages formats, provider presets and
usage parsing from clover_engine.py at the pinned 6a61800 revision. The app does
not launch the upstream tool runner. Signatures, command plans, request review,
context and the usage log belong to Zuno. Both projects' notices ship in the app.

## Zuno 2.1

Zuno adapts the header, composer and message bubble styling of
vendor/clover/ui/ui.html at the existing Clover pin (6a61800). The compact
AppKit panel uses Resources/Zuno.png. Expanded chat retains the Atticus
orb and restricted command bridge. Local wake timing, audio buffering,
the planner and execution receipts are Zuno code.
