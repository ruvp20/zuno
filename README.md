# AION for macOS

AION is a native Swift menu and Dock app with a floating WebKit assistant. It
opens installed apps, answers local time and date requests, and can answer
questions using Apple Intelligence or a local Ollama server. Its commands
work without a model, subscription, or API key.

## Build and run

On an Apple silicon or compatible Intel Mac with macOS 26 or later and Swift Command Line Tools with
the macOS 26 SDK or later, run these commands from the repository root.

```sh
./build.sh
./scripts/test.sh
open dist/AION.app
```

The build uses ad hoc signing for local development. Quit AION before
relaunching a new build. The build stays in this directory. There is no
installer, updater, login item, or telemetry. Delete the built app to remove
it. AION stores preferences under the bundle ID `com.ruvp20.ion`.

## Use AION

Type a request and press Return. Hold Control–Option–Space to speak, or click
the orb to start and click again to finish. On first use, click the orb and
allow microphone access. AION uses Apple's on-device SpeechAnalyzer and lists
installed speech languages in Settings → Voice & Sound. Enable **Wake word**
in that pane to use the wake phrase without holding a key. Pause after the
command to submit it. The microphone stays active while the toggle is on
and AION is idle.

- **Open apps** with “open GitHub”, “bring up my Search browser”, or “open
  GitHub, Terminal and Search”. AION resolves GitHub to GitHub Desktop.
- **Combine actions** with “open GitHub then open Notes” or “open Notes then
  put it on the left”. AION resolves every step before executing and checks
  Accessibility permission for window placement. Use Settings → General
  to set the installed app for “my editor”.
- **Open a website** with “open Chrome and go to spotify.com”.
- **Quit gracefully** with “quit Chrome” or “open Calculator then quit it”.
  Resolve unsaved-work prompts in the target app.
- **Play Spotify** with “open Chrome and open Spotify and play Drake music”.
  For automatic playback, sign in to the Spotify Web Player in Chrome and
  grant macOS Chrome Automation access. Chrome also requires View →
  Developer → Allow JavaScript from Apple Events for page controls. AION
  verifies the named artist, track, and advancing time before reporting
  playback. If automation is unavailable, it can open the search results.
- **Use Finder** with “create a folder called Projects on Desktop” or “find
  PDFs in Downloads”. Select files in Finder for “move these PDFs to
  Documents” or “get rid of these files”. AION previews the selected paths
  before moving them. “Undo the last file action” restores the most recent
  move or Trash action during the current AION session.
- **Ask locally** with “what time is it?” or “what day is it?”.
- **Ask a question** with “What is an ion?”. Apple Intelligence is the default.
  In Settings, choose Commands only to disable answers, or choose Ollama and
  enter an installed model name.
  AION sends only the current question and instructions to the selected model.
  With Ollama, the local server and model determine any onward network use.
- **Search the web** with “search for battery health” after enabling a search
  service in Settings. Your browser sends the query to that service.
- **Control the window** with Command-1 to show AION, Command-comma for
  Settings, Command-W to close, and Escape to cancel or dismiss. Drag the
  status text to reposition the overlay. Click minus to shrink to the orb
  and click the orb to expand it. Command-Q quits.

Cancellation stops pending work. Apps already opened stay open. Model text
cannot invoke commands. The Atticus Settings page keeps its original tabs.
Controls that require unported Atticus services are disabled in this build.
The previous “Hey ION” pronunciation still works alongside “Hey AION”.

## Development

The tests include a CLI dry run, deterministic fixtures and a WebKit check
against the built resources. To inspect the launch target without opening it,
run `.build/aion --dry-run 'open Search'` after the tests. Run
`./scripts/speech-test.sh` to exercise the on-device English speech path
using a generated voice recording.

The graphical app is a universal macOS bundle. Windows and Linux have
source-level command-line launch adapters. To compile the CLI on those
systems with Swift, use `swiftc -enable-bare-slash-regex -parse-as-library Sources/AION.swift Sources/Planner.swift Sources/Platform.swift -o ion`
and run `ion --platform`. The CLI can resolve installed Start Menu shortcuts
on Windows and desktop entries on Linux. Linux uses `/usr/bin/gio` to
request a launch. The two adapters still need testing on their target systems.

See [verification and limitations](docs/PROGRESS.md) and [source credits](docs/UPSTREAM.md).
