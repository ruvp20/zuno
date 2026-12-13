#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
  Sources/AION.swift Sources/Planner.swift Sources/CommandCore.swift Sources/SpokenNames.swift Sources/Platform.swift Sources/Intelligence.swift Sources/ProviderProfile.swift Sources/RequestRouter.swift Tests/Commands.swift -o .build/commands-test
.build/commands-test
swiftc -enable-bare-slash-regex -parse-as-library -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
  Sources/AION.swift Sources/Planner.swift Sources/CommandCore.swift Sources/SpokenNames.swift Sources/Platform.swift -o .build/aion
.build/aion --dry-run 'open TextEdit'
swiftc -enable-bare-slash-regex -parse-as-library -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
  Sources/AtticusPage.swift Sources/AssistantPanel.swift Tests/Overlay.swift -o .build/overlay-test
.build/overlay-test
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
    Sources/{AION,Planner,Platform,SpokenNames,CommandCore,Finder}.swift Tests/FinderTests.swift -o .build/finder-test
.build/finder-test
node Tests/Spotify.js
swiftc -parse-as-library Sources/{LocalRecords,SpeechPlayback,Planner,Platform,CommandCore,AION,SpokenNames}.swift -D ION_APP -enable-bare-slash-regex Tests/Settings.swift -o .build/settings-test
.build/settings-test
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" \
    Sources/{ScreenPicker,AION,Planner,Platform,SpokenNames,CommandCore}.swift Tests/Screen.swift -o .build/screen-test
.build/screen-test
./scripts/provider-test.sh
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" \
    Sources/{AION,Planner,CommandCore,Platform,SpokenNames,LocalPlanner}.swift Tests/LocalPlannerTests.swift -o .build/local-planner-test
.build/local-planner-test
