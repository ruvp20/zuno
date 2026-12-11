#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build dist
stage=$(mktemp -d .build/ion.XXXXXX)
app="$stage/ION.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/ION.iconset"
for arch in arm64 x86_64; do
    swiftc -O -D ION_APP -target "$arch-apple-macos26.0" -module-cache-path .build/module-cache Sources/*.swift -o "$stage/ION-$arch"
done
lipo -create "$stage/ION-arm64" "$stage/ION-x86_64" -output "$app/Contents/MacOS/ION"
swift -module-cache-path .build/module-cache scripts/icon.swift "$stage/ION.iconset"
iconutil -c icns "$stage/ION.iconset" -o "$app/Contents/Resources/ION.icns"
cp Info.plist "$app/Contents/"
cp -R ui licenses "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ -e dist/ION.app ]]; then
    mv dist/ION.app "$stage/previous"
fi
if ! mv "$app" dist/ION.app; then
    if [[ -d "$stage/previous" ]]; then mv "$stage/previous" dist/ION.app; fi
    exit 1
fi
echo "Built dist/ION.app"
