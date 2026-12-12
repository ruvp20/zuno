# Zuno for macOS

![Zuno particle-ring logo](Resources/Zuno.png)

Zuno 1.1 uses the native Swift app in Sources and the Atticus interface in ui.
The signed app uses the existing Zuno bundle identity. The pinned Clover
reference and its license remain in vendor/clover.

## Build and test

Requires macOS 26 or later, the macOS 26 SDK or later, and Python 3.

```sh
./build.sh
./scripts/test.sh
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

## How requests run

Use Control–Option–Space or the orb. Enable the wake word in Voice & Sound.
Typed and spoken submissions go through Sources/RequestRouter.swift.

1. Local commands use Catalog to resolve installed apps and build a complete
   list of typed steps. Missing or ambiguous targets stop planning. Finder
   previews precede execution. Online services such as Spotify still need connectivity.
2. Assisted app actions require Maximum capability, an OpenAI-compatible
   provider and Suggest app actions. An unresolved app request can produce one
   open, minimize or restore proposal. Zuno validates the target locally and
   asks for approval before execution.
3. Questions use the selected answer provider. Offline only permits Apple’s
   on-device model. Offline first defaults to local commands followed by
   answers. Commands only turns off AI. Compatible API requests require review.
   Set the endpoint, model and Keychain key in Intelligence.

The migration reads the wake name and opt-in once from the earlier Zuno
settings. Review other settings in the native interface.

For local builds, use the same Keychain code-signing identity and launch from
`/Applications/Zuno.app`. The build automatically uses **Zuno Local Signing**
when present. For another identity, set `ZUNO_CODESIGN_IDENTITY`. macOS keeps
its own permission decisions. It may ask for fresh approval when moving from an
ad hoc build to a signed build. The install script checks that updates satisfy
the installed app’s signing requirement before replacing it.
[Apple’s signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/)


## Roadmap

- Expand the local planner with clarification turns, cross-request targets,
  dependency tracking and structured per-step receipts.
- Measure command coverage on held-out speech examples before adding a
  lightweight local intent classifier. Require abstention for ambiguous matches.
- Extend provider support using the pinned Clover message adapters. Bound plans
  to eight steps and validate every step before execution. Add per-request usage
  accounting and opt-in, revalidated workflows.
- Exercise signed builds with real speech, Finder selections and authenticated
  Spotify playback. Record evidence in [Progress](docs/PROGRESS.md).
