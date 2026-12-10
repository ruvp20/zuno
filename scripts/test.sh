#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -D ION_APP -target arm64-apple-macos26.0 -module-cache-path .build/module-cache \
  Sources/AION.swift Sources/Intelligence.swift Tests/Commands.swift -o .build/commands-test
.build/commands-test
swiftc -parse-as-library -target arm64-apple-macos26.0 -module-cache-path .build/module-cache \
  Sources/AION.swift -o .build/aion
.build/aion --dry-run 'open TextEdit'
swiftc -parse-as-library -target arm64-apple-macos26.0 -module-cache-path .build/module-cache \
  Tests/Overlay.swift -o .build/overlay-test
.build/overlay-test
