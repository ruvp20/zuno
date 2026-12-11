#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
say -v Samantha -o .build/wake.aiff 'Hey Ion, open GitHub and then open Notes.'
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
    Sources/{Voice,Intelligence,AION,Planner,Platform}.swift Tests/Speech.swift -o .build/speech-test
.build/speech-test
