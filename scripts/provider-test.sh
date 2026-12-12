#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" \
    Sources/{AION,Planner,SpokenNames,CommandCore,Platform,ProviderProfile,Intelligence}.swift \
    Tests/ProviderTransport.swift -o .build/provider-transport
python3 Tests/ProviderTransport.py
