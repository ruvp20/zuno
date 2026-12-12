#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
  Sources/AION.swift Sources/Planner.swift Sources/SpokenNames.swift Sources/Platform.swift Sources/Intelligence.swift Sources/RequestRouter.swift Tests/Commands.swift -o .build/commands-test
.build/commands-test
swiftc -enable-bare-slash-regex -parse-as-library -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
  Sources/AION.swift Sources/Planner.swift Sources/SpokenNames.swift Sources/Platform.swift -o .build/aion
.build/aion --dry-run 'open TextEdit'
swiftc -enable-bare-slash-regex -parse-as-library -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
  Sources/AtticusPage.swift Sources/AssistantPanel.swift Tests/Overlay.swift -o .build/overlay-test
.build/overlay-test
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
    Sources/{AION,Planner,Platform,SpokenNames,Finder}.swift Tests/FinderTests.swift -o .build/finder-test
.build/finder-test
node Tests/Spotify.js
