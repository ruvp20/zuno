#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex -O -D ION_APP -target "$(uname -m)-apple-macos26.0" \
    Sources/{AION,Planner,SpokenNames,CommandCore,Platform,ProviderProfile,Intelligence,RequestRouter}.swift \
    Tests/Benchmark.swift -o .build/zuno-benchmark
.build/zuno-benchmark
