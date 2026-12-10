# AION

AION is an offline-first macOS assistant in development. This checkpoint exposes a
typed app-launch command through a development CLI. It needs no account, model,
API key, or network access to resolve an installed application.

## Build and try

Use Apple Silicon, macOS 26 or later, and Xcode Command Line Tools with a compatible SDK.

```sh
mkdir -p .build
swiftc -parse-as-library -target arm64-apple-macos26.0 \
  -module-cache-path .build/module-cache Sources/AION.swift -o .build/aion
.build/aion --dry-run 'open Search'
.build/aion --dry-run 'bring up Search browser'
.build/aion 'open TextEdit'
```

The Search examples require the Search app. The launch command asks macOS to
open the resolved bundle and emits a JSON receipt once macOS returns a matching
running app. A dry run emits the plan without opening it. Commands that are
unsupported, unresolved, or ambiguous exit with an error. Discovery covers
standard application directories on the startup disk.

The voice interface, Atticus overlay, compound commands, Spotify workflows,
and cloud provider integration are pending. See [progress](docs/PROGRESS.md)
and [upstream provenance](docs/UPSTREAM.md).
