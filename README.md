# Zuno for macOS

![Zuno particle-ring logo](Resources/Zuno.png)

Zuno uses the Clover app by Hackyard as its base. The native voice pipeline,
on-device wake recognizer, floating orb, Settings, dictation, meetings, and
provider integration come from the pinned MIT-licensed Clover source.
Zuno’s app identity, settings, and data are independent of Clover’s.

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
python3 scripts/check-clover.py --dry-run 'open chrime'
```

## Use Zuno

Open **Settings → General → Hands-free** from the Zuno menu bar item. Turn on
**Wake word** and allow Microphone and Speech Recognition when macOS asks.
Say **“Zuno”** or **“Hey Zuno”**, then give your request after the listening
cue. Use **Control–Option–Shift–Space** to talk directly. The default includes
Shift so the two apps can run together with Clover’s usual shortcut.
You can record a different shortcut in General.

**Speech model** under **General** switches between Apple Speech, Apple Dictation, and local Whisper. The Whisper
controls handle model download and selection and use the locally installed
whisper.cpp server. **Intelligence** has Clover’s provider settings,
including API key, base URL and model selection. Supported instant app commands
work locally. Other requests may use the provider you set up.

The Settings window is separate from the nonactivating orb. **Open at login**
registers with macOS only when turned on. Zuno’s preferences and history live
in `~/.config/zuno`.

For local builds, use the same Keychain code-signing identity and launch from
`/Applications/Zuno.app`. The build automatically uses **Zuno Local Signing**
when present. For another identity, set `ZUNO_CODESIGN_IDENTITY`. macOS keeps
its own permission decisions. It may ask for fresh approval when moving from an
ad hoc build to a signed build. The install script checks that updates satisfy
the installed app’s signing requirement before replacing it.
[Apple’s signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/)

If screen features report that access is unavailable, go to **Zuno Settings →
Account & Access → Screen Recording** to open the macOS privacy pane. Enable
the app at `/Applications/Zuno.app` and relaunch it if macOS asks. Zuno checks
the macOS grant before using screen context. An older build’s Screen Recording
entry may need to be replaced with the installed app.

## Source and attribution

The active app is built from `vendor/clover`. The previous Zuno implementation
remains in `Sources`, `ui`, and `Tests`, with a separate
`scripts/build-legacy.sh` command. The pinned Clover source and its notices
are preserved in [vendor/clover](vendor/clover). The Zuno build changes are in
[scripts/stage-clover.py](scripts/stage-clover.py), and verification results are
in [docs/PROGRESS.md](docs/PROGRESS.md).
