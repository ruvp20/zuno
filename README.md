# ION for macOS

ION is a native Swift menu and Dock app with a floating WebKit assistant. It
opens installed apps, answers local time and date requests, and can answer
questions using Apple Intelligence or a local Ollama server. Its commands
work without a model, subscription, or API key.

## Build and run

On Apple Silicon with macOS 26 or later and Swift Command Line Tools with
the macOS 26 SDK or later, run these commands from the repository root.

```sh
./build.sh
./scripts/test.sh
open dist/ION.app
```

The build uses ad hoc signing for local development. Quit ION before
relaunching a new build. The build stays in this directory. There is no
installer, updater, login item, or telemetry. Delete the built app to remove
it. ION stores preferences under the bundle ID `com.ruvp20.ion`.

## Use ION

Type a request and press Return. Hold Control–Option–Space to speak, or click
the orb to start and click again to finish. On first use, click the orb and
allow microphone and speech recognition access. On-device recognition requires
a supported language with speech assets available on this Mac.

- **Open an app** with “bring up my Search browser” or “launch TextEdit”.
  The named app must be installed. Use “open Safari and open Notes” to open
  multiple apps. Each step needs its own verb. ION checks all targets before
  it starts and skips duplicates.
- **Ask locally** with “what time is it?” or “what day is it?”.
- **Ask a question** with “What is an ion?”. Apple Intelligence is the default.
  In Settings, choose Commands only to disable answers, or choose Ollama and
  enter an installed model name. Use Test model to check the selected model.
  ION sends only the current question and instructions to the selected model.
  With Ollama, the local server and model determine any onward network use.
- **Search the web** with “search for battery health” after enabling a search
  service in Settings. Your browser sends the query to that service.
- **Control the window** with Command-1 to show ION, Command-comma for
  Settings, Command-W to close, and Escape to cancel or dismiss. Drag the
  status text to reposition the overlay. Click minus to shrink to the orb
  and click the orb to expand it. Command-Q quits.

Cancellation stops pending work. Apps already opened stay open. Model text
cannot invoke commands. File changes, window arrangement, wake-word listening,
persistent workflows, music playback and remote AI accounts are outside this
development build.

## Development

The tests include a CLI dry run, deterministic fixtures and a WebKit check
against the built resources. To inspect the launch target without opening it,
run `.build/aion --dry-run 'open Search'` after the tests.

See [verification and limitations](docs/PROGRESS.md) and [source credits](docs/UPSTREAM.md).
