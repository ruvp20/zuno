# Zuno for macOS

![Zuno particle-ring logo](Resources/Zuno.png)

Zuno 2.2 is a native Swift assistant for macOS. It uses Zuno’s own command
planner, a movable Atticus spatial orb, and the Clover palette, audio cue,
local wake strategy and provider formats.
The signed app uses the existing Zuno bundle identity. The pinned Clover
reference and its license remain in vendor/clover.

## Build and test

Requires macOS 26 or later, the macOS 26 SDK or later, and Python 3.

```sh
./build.sh
./scripts/test.sh
./scripts/speech-test.sh
./scripts/benchmark.sh
./scripts/install.sh
open -a /Applications/Zuno.app
```

The build is universal for Apple silicon and Intel. The build command only
packages and signs the app. The install script places it in Applications.
To check app resolution without opening the target, run the following command.

```sh
.build/aion --dry-run 'open Search'
.build/aion --dry-run 'open chrime and open geethub dekstop'
```

The test script builds the dry-run CLI and requires Node.js for Spotify fixtures.
The CLI dry run supports app launches. Use the app for other actions.
The test suite requires a graphical session and runs a temporary loopback provider
fixture. The speech fixtures require local English recognition assets and the
Samantha, Rishi and Daniel voices. Benchmarks expect Search, Google Chrome,
GitHub Desktop and Notes to be installed. The installer moves the previous
verified installation to Trash after a successful replacement. Launch is separate.

## How requests run

Use Control–Option–Space or the orb. Enable the wake word in Voice & Sound.
Typed and spoken submissions go through Sources/RequestRouter.swift.

1. **System commands.** Zuno builds a typed plan on the Mac. Installed apps,
   explicit HTTP and HTTPS addresses, clock, window, file and supported media
   actions use this path. Finder changes still require a preview. Website
   access and streaming need connectivity.
2. **On-device planner.** When wording is unfamiliar, Apple’s Foundation
   Models framework can propose up to six ordered steps. Zuno checks the
   supplied names and addresses against the request, resolves apps locally
   and shows the proposed steps before running them. This supports apps,
   windows, explicit domains, YouTube searches and Spotify actions. Turn
   this off in Settings → Intelligence → On-device planner. If the model is
   unavailable, direct commands still work. Commands only disables AI.
3. **Answer provider and optional cloud fallback.** Select the API endpoint,
   model and Keychain key in Intelligence. Zuno asks before sending to the
   compatible API. Maximum capability with Suggest app actions also allows
   reviewed cloud proposals for opening, minimizing or restoring apps.
   Offline only keeps AI on the Mac. Questions can also use Apple Intelligence
   or local Ollama according to the selected mode. Models cannot run shell
   commands. A failed execution is never repeated through a model.

The migration reads the wake name and opt-in once from the earlier Zuno
settings. Review other settings in the native interface.

For local builds, use the same Keychain code-signing identity and launch from
`/Applications/Zuno.app`. The build automatically uses **Zuno Local Signing**
when present. For another identity, set `ZUNO_CODESIGN_IDENTITY`. macOS keeps
its own permission decisions. It may ask for fresh approval when moving from an
ad hoc build to a signed build. The install script checks that updates satisfy
the installed app’s signing requirement before replacing it.
[Apple’s signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/)


## Using the new features

- Say “Zuno” or “Hey Zuno” followed by a request. Voice & Sound lets you
  select the input, listening cue and wake listener. Continuous Apple Speech
  is the default. The dedicated Clover-style listener is also available, and
  is used for Whisper. The microphone pauses during spoken
  responses. You can say the whole request without waiting for the cue.
  A partial wake spelling can trigger feedback, but a matching wake phrase
  is required before the command can run. After a pause on “and” or “go to”,
  Zuno listens longer for the next step.
- Click the Zuno logo to type, drag it to reposition, or right-click for Settings.
  The compact panel loads chat on demand and releases it after folding when
  there is no draft. Up to five recent answers return when you expand it.
- Try “Open Chrome and go to Spotify and play Karan Aujla”. After Chrome
  opens, Zuno goes straight to Spotify search. It looks for a matching artist
  and checks that playback advances. Press the voice shortcut during a running
  command to cancel pending steps and start a new request. Steps already
  handed off to macOS or Chrome can still take effect.
- Try “fire up Chrome, then go to spotify.com” or “open Notes and open GitHub”.
  Distinct adjacent launches can overlap in pairs. Explicit order, file, media,
  browser and window actions remain sequential. Chrome playback depends on
  a signed-in Spotify session. If Chrome scripting is unavailable for an artist
  search, Zuno can use existing macOS Accessibility access to press Play on the
  exact artist result in the active tab. This fallback expects the English
  Spotify controls.
- Say “Hey Zuno, pause Spotify”, “Zuno, resume”, “skip this song” or
  “stop the music”. Chrome Automation selects an existing Spotify tab.
  Accessibility controls the web player when available. Zuno checks the
  playback state and track change. Media confirmations are visual so Zuno
  can listen again without talking over the music.
- Try “Open Chrome youtube.com and play Ashke by Karan Aujla” or “Open
  Chrome docs.swift.org”. Addresses work across sites. Automatic playback
  requires a supported player. YouTube uses the displayed title, watch
  link and player progress with Accessibility access. English controls,
  sign-in, region restrictions and ads can affect verification.
- Try “minimize it”, “restore the other one” or “put them side by side”.
  Each of the two most recent successful app targets expires after two minutes.
  Clearing recent requests clears that context. Use Memory for local app aliases.
- Save a local plan under a unique name in Agents. Say “run my Work” for a
  routine called Work. The current registry and normal approvals apply again.
- Select a window or display with the system picker. Drag in the preview to
  crop and double-click to reset. Read text locally or review the selected
  image before asking a compatible vision model.
- In Intelligence select Provider API, a service, endpoint and model ID. Fetch
  models when the endpoint supports it. Credentials are kept in Keychain.
  Usage shows the latest 200 API calls with model, tokens, time and known cost.
  Enter optional per-million input/output USD rates for an estimate when the
  provider omits cost. Missing figures appear as a dash. No prompts or image
  data are stored in usage entries. Clear usage removes these records.

## Verification and limits

See [progress](docs/PROGRESS.md), [measurements](docs/PERFORMANCE.md) and
[upstream pins](docs/UPSTREAM.md). The local classifier uses a small fixed
phrase vocabulary and synonyms. It does not train on conversations. The API
layer uses reviewed, non-streaming HTTP requests and excludes upstream agent
loops. Availability of remote models and image inputs depends on the endpoint.
