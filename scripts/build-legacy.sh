#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist/legacy
stage=$(mktemp -d .build/ion.XXXXXX)
app="$stage/Zuno.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/ION.iconset"
for arch in arm64 x86_64; do
    swiftc -enable-bare-slash-regex -O -D ION_APP -target "$arch-apple-macos26.0" -module-cache-path .build/module-cache Sources/*.swift -o "$stage/ION-$arch"
done
lipo -create "$stage/ION-arm64" "$stage/ION-x86_64" -output "$app/Contents/MacOS/Zuno"
swift -module-cache-path .build/module-cache scripts/icon.swift "$stage/ION.iconset"
iconutil -c icns "$stage/ION.iconset" -o "$app/Contents/Resources/Zuno.icns"
cp docs/PROGRESS.md "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
cp -R ui licenses "$app/Contents/Resources/"
cp Resources/chrome-spotify.js "$app/Contents/Resources/"
cp Resources/Pip.wav "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ -e dist/legacy/Zuno.app ]]; then
    mv dist/legacy/Zuno.app "$stage/previous"
fi
if ! mv "$app" dist/legacy/Zuno.app; then
    if [[ -d "$stage/previous" ]]; then mv "$stage/previous" dist/legacy/Zuno.app; fi
    exit 1
fi
echo "Built dist/legacy/Zuno.app"
